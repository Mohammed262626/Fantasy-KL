-- =========================================================
-- 0022 — University app: My Team / Points / Transfers
-- =========================================================
-- Adds the two facts the Home tabs need (player price movement) and the
-- atomic actions behind them:
--   uni_set_lineup      swap starters/bench while keeping 4-4-2 legal
--   uni_set_captain     set C / V (or clear them)
--   uni_apply_transfers sell/buy in one transaction, with hits + bank

alter table public.uni_players
  add column if not exists price_change numeric(3,1) not null default 0.0;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.uni_players'::regclass
      and conname = 'uni_players_price_change_check'
  ) then
    alter table public.uni_players
      add constraint uni_players_price_change_check
      check (price_change between -3.0 and 3.0);
  end if;
end;
$$;

-- free transfers may reach 0 after they are spent
alter table public.uni_squads
  drop constraint if exists uni_squads_free_transfers_check;
alter table public.uni_squads
  add constraint uni_squads_free_transfers_check
  check (free_transfers between 0 and 5);

-- a small, deterministic price movement for the seeded market (demo data)
update public.uni_players p
set price_change = 0.1
where p.id in (
  select id from public.uni_players order by price desc, id limit 6
);
update public.uni_players p
set price_change = -0.1
where p.id in (
  select id from public.uni_players order by price asc, id limit 4
);

-- ---------------------------------------------------------------------------
-- helpers
-- ---------------------------------------------------------------------------

create or replace function public.uni_current_squad()
returns uuid
language sql
stable
security definer
set search_path = public, auth
as $$
  select id from public.uni_squads where user_id = auth.uid();
$$;

create or replace function public.uni_assert_editable()
returns void
language plpgsql
stable
security definer
set search_path = public, auth
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if exists (
    select 1 from public.uni_gameweeks
    where is_current and deadline <= now()
  ) then
    raise exception 'deadline_passed';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- lineup: only 1-4-4-2 starters are accepted; bench order is preserved
-- ---------------------------------------------------------------------------

create or replace function public.uni_set_lineup(
  p_starters uuid[],
  p_bench uuid[]
) returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_squad uuid;
  v_count int;
begin
  perform public.uni_assert_editable();
  v_squad := public.uni_current_squad();
  if v_squad is null then raise exception 'no_squad'; end if;

  if p_starters is null or array_length(p_starters, 1) is distinct from 11 then
    raise exception 'starters_size';
  end if;
  if p_bench is null or array_length(p_bench, 1) is distinct from 4 then
    raise exception 'bench_size';
  end if;
  if p_starters && p_bench then
    raise exception 'player_in_both';
  end if;
  if (select count(distinct x) from unnest(p_starters) x) is distinct from 11
     or (select count(distinct x) from unnest(p_bench) x) is distinct from 4 then
    raise exception 'duplicate_player';
  end if;

  select count(*) into v_count
  from public.uni_squad_players
  where squad_id = v_squad and player_id = any(p_starters || p_bench);
  if v_count is distinct from 15 then
    raise exception 'invalid_player';
  end if;

  if (select count(*) from public.uni_players
      where id = any(p_starters) and position = 'GK') is distinct from 1
     or (select count(*) from public.uni_players
      where id = any(p_starters) and position = 'DEF') is distinct from 4
     or (select count(*) from public.uni_players
      where id = any(p_starters) and position = 'MID') is distinct from 4
     or (select count(*) from public.uni_players
      where id = any(p_starters) and position = 'FWD') is distinct from 2 then
    raise exception 'invalid_formation';
  end if;

  update public.uni_squad_players sp
  set is_starter = s.is_starter,
      sub_order = s.sub_order
  from (
    select id, true as is_starter, null::int as sub_order
    from unnest(p_starters) as x(id)
    union all
    select id, false as is_starter, b.ord::int as sub_order
    from unnest(p_bench) with ordinality as b(id, ord)
  ) s
  where sp.squad_id = v_squad and sp.player_id = s.id;

  -- C/V must be on the pitch
  update public.uni_squad_players
  set is_captain = false
  where squad_id = v_squad and is_captain and not (player_id = any(p_starters));
  update public.uni_squad_players
  set is_vice = false
  where squad_id = v_squad and is_vice and not (player_id = any(p_starters));
end;
$$;

-- ---------------------------------------------------------------------------
-- captain / vice
-- ---------------------------------------------------------------------------

create or replace function public.uni_set_captain(
  p_captain uuid,
  p_vice uuid
) returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_squad uuid;
begin
  perform public.uni_assert_editable();
  v_squad := public.uni_current_squad();
  if v_squad is null then raise exception 'no_squad'; end if;

  if p_captain is not null and p_captain = p_vice then
    raise exception 'same_player';
  end if;

  if p_captain is not null and not exists (
    select 1 from public.uni_squad_players
    where squad_id = v_squad and player_id = p_captain
      and is_starter
  ) then
    raise exception 'captain_not_starting';
  end if;
  if p_vice is not null and not exists (
    select 1 from public.uni_squad_players
    where squad_id = v_squad and player_id = p_vice
      and is_starter
  ) then
    raise exception 'vice_not_starting';
  end if;

  update public.uni_squad_players
  set is_captain = (player_id = p_captain),
      is_vice = (player_id = p_vice)
  where squad_id = v_squad;
end;
$$;

-- ---------------------------------------------------------------------------
-- transfers: same position, budget, max 3 per club, hits
-- ---------------------------------------------------------------------------

create or replace function public.uni_apply_transfers(
  p_out uuid[],
  p_in uuid[]
) returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_squad uuid;
  v_gw uuid;
  v_n int;
  v_free int;
  v_free_before int;
  v_extra int;
  v_out_value numeric(6,1);
  v_in_value numeric(6,1);
  v_bank numeric(6,1);
  v_bad int;
begin
  perform public.uni_assert_editable();
  v_squad := public.uni_current_squad();
  if v_squad is null then raise exception 'no_squad'; end if;

  if p_out is null or p_in is null
     or array_length(p_out, 1) is distinct from array_length(p_in, 1)
     or coalesce(array_length(p_out, 1), 0) = 0 then
    raise exception 'transfer_shape';
  end if;
  v_n := array_length(p_out, 1);
  if (select count(distinct x) from unnest(p_out) x) is distinct from v_n
     or (select count(distinct x) from unnest(p_in) x) is distinct from v_n then
    raise exception 'duplicate_player';
  end if;

  -- outs must belong to the squad
  if (select count(*) from public.uni_squad_players
      where squad_id = v_squad and player_id = any(p_out)) is distinct from v_n then
    raise exception 'invalid_player_out';
  end if;
  -- ins must exist, be active, and not already be owned
  if (select count(*) from public.uni_players
      where id = any(p_in) and is_active) is distinct from v_n then
    raise exception 'invalid_player_in';
  end if;
  if exists (
    select 1 from public.uni_squad_players
    where squad_id = v_squad and player_id = any(p_in)
  ) then
    raise exception 'player_already_owned';
  end if;

  -- each pair must share a position
  if exists (
    select 1
    from unnest(p_out) with ordinality as o(id, ord)
    join unnest(p_in) with ordinality as i(id, ord) using (ord)
    join public.uni_players po on po.id = o.id
    join public.uni_players pi on pi.id = i.id
    where po.position <> pi.position
  ) then
    raise exception 'position_mismatch';
  end if;

  -- max 3 per club after the moves
  select count(*) into v_bad
  from (
    select p.club_id
    from public.uni_players p
    where p.id in (
      select player_id from public.uni_squad_players
      where squad_id = v_squad and not (player_id = any(p_out))
      union all
      select unnest(p_in)
    )
    group by p.club_id
    having count(*) > 3
  ) x;
  if v_bad > 0 then raise exception 'max_3_per_club'; end if;

  -- money
  select coalesce(sum(sp.purchase_price), 0) into v_out_value
  from public.uni_squad_players sp
  where sp.squad_id = v_squad and sp.player_id = any(p_out);
  select coalesce(sum(p.price), 0) into v_in_value
  from public.uni_players p
  where p.id = any(p_in);

  select bank, free_transfers into v_bank, v_free_before
  from public.uni_squads where id = v_squad;
  v_bank := v_bank - (v_in_value - v_out_value);
  if v_bank < 0 then raise exception 'over_budget'; end if;

  v_extra := greatest(0, v_n - v_free_before);
  v_free := greatest(0, v_free_before - v_n);

  select id into v_gw from public.uni_gameweeks where is_current limit 1;

  -- log the moves while the outgoing rows still exist
  insert into public.uni_transfers
    (squad_id, gameweek_id, player_out_id, player_in_id,
     price_out, price_in, points_hit)
  select
    v_squad, v_gw, o.id, i.id, po.purchase_price, pi.price,
    case when o.ord <= v_free_before then 0 else 4 end
  from unnest(p_out) with ordinality as o(id, ord)
  join unnest(p_in) with ordinality as i(id, ord) using (ord)
  join public.uni_squad_players po
    on po.squad_id = v_squad and po.player_id = o.id
  join public.uni_players pi on pi.id = i.id;

  -- insert replacements, inheriting the outgoing player's slot and badges
  insert into public.uni_squad_players
    (squad_id, player_id, is_starter, is_captain, is_vice, sub_order, purchase_price)
  select
    v_squad, pi.id, op.is_starter, op.is_captain, op.is_vice,
    op.sub_order, pi.price
  from unnest(p_out) with ordinality as o(id, ord)
  join unnest(p_in) with ordinality as i(id, ord) using (ord)
  join public.uni_squad_players op
    on op.squad_id = v_squad and op.player_id = o.id
  join public.uni_players pi on pi.id = i.id;

  delete from public.uni_squad_players
  where squad_id = v_squad and player_id = any(p_out);

  update public.uni_squads
  set bank = v_bank,
      free_transfers = v_free
  where id = v_squad;
end;
$$;

revoke all on function public.uni_current_squad() from public;
revoke all on function public.uni_assert_editable() from public;
revoke all on function public.uni_set_lineup(uuid[], uuid[]) from public;
revoke all on function public.uni_set_captain(uuid, uuid) from public;
revoke all on function public.uni_apply_transfers(uuid[], uuid[]) from public;

grant execute on function public.uni_current_squad() to authenticated;
grant execute on function public.uni_assert_editable() to authenticated;
grant execute on function public.uni_set_lineup(uuid[], uuid[]) to authenticated;
grant execute on function public.uni_set_captain(uuid, uuid) to authenticated;
grant execute on function public.uni_apply_transfers(uuid[], uuid[]) to authenticated;