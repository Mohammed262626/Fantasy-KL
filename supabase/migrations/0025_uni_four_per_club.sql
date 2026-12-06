-- =========================================================
-- 0025 — University app: max 4 players from one club
-- =========================================================
-- Replaces the two RPCs that enforce the per-club cap so the rule
-- (and the error code it raises) matches the UI:
--   squad creation  public.uni_create_squad(text, uuid[], uuid[], uuid[])
--   transfers       public.uni_apply_transfers(uuid[], uuid[])
-- Everything else is byte-for-byte the 0021/0022 behaviour.

-- ---------------------------------------------------------------------------
-- squad creation
-- ---------------------------------------------------------------------------

create or replace function public.uni_create_squad(
  p_name text,
  p_all uuid[],
  p_starters uuid[],
  p_bench uuid[]
) returns uuid
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_uid uuid := auth.uid();
  v_squad_id uuid;
  v_spent numeric(6,1);
  v_count int;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if exists (select 1 from public.uni_squads where user_id = v_uid) then
    raise exception 'squad_exists';
  end if;

  -- shape
  if p_all is null or array_length(p_all, 1) is distinct from 15 then
    raise exception 'squad_size';
  end if;
  if (select count(distinct x) from unnest(p_all) x) is distinct from 15 then
    raise exception 'duplicate_player';
  end if;
  if p_starters is null or array_length(p_starters, 1) is distinct from 11 then
    raise exception 'starters_size';
  end if;
  if p_bench is null or array_length(p_bench, 1) is distinct from 4 then
    raise exception 'bench_size';
  end if;
  if (select count(distinct x) from unnest(p_starters) x) is distinct from 11
     or (select count(distinct x) from unnest(p_bench) x) is distinct from 4 then
    raise exception 'duplicate_player';
  end if;
  if not (p_starters <@ p_all) or not (p_bench <@ p_all) then
    raise exception 'player_not_in_squad';
  end if;
  if p_starters && p_bench then
    raise exception 'player_in_both';
  end if;

  -- every player must exist and be selectable
  select count(*) into v_count
  from public.uni_players
  where id = any(p_all) and is_active;
  if v_count is distinct from 15 then
    raise exception 'invalid_player';
  end if;

  -- position quotas
  if (select count(*) from public.uni_players
      where id = any(p_all) and position = 'GK') is distinct from 2 then
    raise exception 'quota_gk';
  end if;
  if (select count(*) from public.uni_players
      where id = any(p_all) and position = 'DEF') is distinct from 5 then
    raise exception 'quota_def';
  end if;
  if (select count(*) from public.uni_players
      where id = any(p_all) and position = 'MID') is distinct from 5 then
    raise exception 'quota_mid';
  end if;
  if (select count(*) from public.uni_players
      where id = any(p_all) and position = 'FWD') is distinct from 3 then
    raise exception 'quota_fwd';
  end if;

  -- max 4 from any one club
  if exists (
    select 1 from public.uni_players
    where id = any(p_all)
    group by club_id
    having count(*) > 4
  ) then
    raise exception 'max_4_per_club';
  end if;

  -- starters must form 1-4-4-2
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

  -- bench = one of each position
  if (select count(*) from public.uni_players
      where id = any(p_bench) and position = 'GK') is distinct from 1
     or (select count(*) from public.uni_players
      where id = any(p_bench) and position = 'DEF') is distinct from 1
     or (select count(*) from public.uni_players
      where id = any(p_bench) and position = 'MID') is distinct from 1
     or (select count(*) from public.uni_players
      where id = any(p_bench) and position = 'FWD') is distinct from 1 then
    raise exception 'invalid_bench';
  end if;

  -- budget
  select coalesce(sum(price), 0) into v_spent
  from public.uni_players
  where id = any(p_all);
  if v_spent > 100.0 + 0.001 then
    raise exception 'over_budget';
  end if;

  insert into public.uni_squads (user_id, name, bank, free_transfers)
  values (
    v_uid,
    coalesce(nullif(btrim(p_name), ''), 'My Club'),
    100.0 - v_spent,
    1
  )
  returning id into v_squad_id;

  insert into public.uni_squad_players
    (squad_id, player_id, is_starter, is_captain, is_vice, sub_order, purchase_price)
  select v_squad_id, p.id, true, false, false, null, p.price
  from unnest(p_starters) as s(id)
  join public.uni_players p on p.id = s.id;

  insert into public.uni_squad_players
    (squad_id, player_id, is_starter, is_captain, is_vice, sub_order, purchase_price)
  select v_squad_id, p.id, false, false, false, b.ord::int, p.price
  from unnest(p_bench) with ordinality as b(id, ord)
  join public.uni_players p on p.id = b.id;

  return v_squad_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- transfers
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

  -- max 4 per club after the moves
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
    having count(*) > 4
  ) x;
  if v_bad > 0 then raise exception 'max_4_per_club'; end if;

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

revoke all on function public.uni_create_squad(text, uuid[], uuid[], uuid[]) from public;
revoke all on function public.uni_apply_transfers(uuid[], uuid[]) from public;

grant execute on function public.uni_create_squad(text, uuid[], uuid[], uuid[]) to authenticated;
grant execute on function public.uni_apply_transfers(uuid[], uuid[]) to authenticated;