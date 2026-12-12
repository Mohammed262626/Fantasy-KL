-- =========================================================
-- 0040 — University app: transfer updates the squad row in place
-- =========================================================
-- Fixes "duplicate key value violates unique constraint uni_squad_sub_order"
-- raised when confirming a transfer.
--
-- uni_apply_transfers used to INSERT the incoming player reusing the outgoing
-- player's sub_order/slot and only then DELETE the outgoing row. Because
-- uni_squad_sub_order is a plain (non-deferrable) unique index, the insert
-- collided with the still-present outgoing row whenever that player was on the
-- bench (sub_order 1..4). The same insert-before-delete order could also break
-- uni_squad_one_captain / uni_squad_one_vice when the captain or vice was sold.
--
-- The replacement now takes over the outgoing player's row with a single
-- UPDATE, so slot, sub_order, starter flag and the armband all carry over with
-- no transient duplicate — and no change to the constraints themselves.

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

  if (select count(*) from public.uni_squad_players
      where squad_id = v_squad and player_id = any(p_out)) is distinct from v_n then
    raise exception 'invalid_player_out';
  end if;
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

  -- Log the deal first: this reads the outgoing purchase_price, which the
  -- UPDATE below overwrites on the same row.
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

  -- Incoming player takes over the outgoing player's row: same slot, sub_order,
  -- starter flag and armband. Updating in place keeps every unique constraint
  -- satisfied — no duplicate sub_order, still exactly one captain/vice.
  update public.uni_squad_players sp
  set player_id = i.id,
      purchase_price = pi.price
  from unnest(p_out) with ordinality as o(id, ord)
  join unnest(p_in) with ordinality as i(id, ord) using (ord)
  join public.uni_players pi on pi.id = i.id
  where sp.squad_id = v_squad and sp.player_id = o.id;

  update public.uni_squads
  set bank = v_bank,
      free_transfers = v_free
  where id = v_squad;
end;
$$;

revoke all on function public.uni_apply_transfers(uuid[], uuid[]) from public;
grant execute on function public.uni_apply_transfers(uuid[], uuid[]) to authenticated;
