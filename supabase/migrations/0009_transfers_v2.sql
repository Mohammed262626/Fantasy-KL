-- 0009 — Transfers v2
--
-- Product rules now live in the DB:
--   * hit = 4 points per transfer beyond the free bank (configurable)
--   * free-transfer bank grows to 5 (configurable)
--   * sell price = purchase + half the profit, floor-rounded to 0.1
--   * batch validation on the final squad state, price snapshots, idempotency
--   * reversals (buy back the player you sold this GW) cancel both transfers
--   * Free Hit / Wildcard zero the hits, injury/suspension warn but don't block

-- ---------- configurable rules ----------
create table if not exists app.settings (
  key text primary key,
  value jsonb not null
);
insert into app.settings (key, value) values
  ('transfer_hit', '4'::jsonb),
  ('free_transfer_cap', '5'::jsonb)
on conflict (key) do update set value = excluded.value;

alter table app.settings enable row level security;
drop policy if exists settings_read on app.settings;
create policy settings_read on app.settings for select to authenticated using (true);

-- ---------- entries ----------
alter table app.entries add column if not exists chip_free_hit_gw int;

alter table app.entries drop constraint if exists entries_free_transfers_bank_check;
alter table app.entries
  add constraint entries_free_transfers_bank_check
  check (free_transfers_bank between 1 and 5);

-- ---------- transfers ledger ----------
alter table app.transfers
  add column if not exists seq bigserial,
  add column if not exists batch_id uuid,
  add column if not exists sell_price numeric(4,1),
  add column if not exists buy_price numeric(4,1),
  add column if not exists hit int not null default 0,
  add column if not exists reversed_by uuid references app.transfers(id);

create index if not exists transfers_batch_idx on app.transfers(batch_id);
create index if not exists transfers_gw_entry_idx on app.transfers(entry_id, gameweek_id);

-- ---------- sell price (single source of truth) ----------
create or replace function app.sell_price(p_purchase numeric, p_now numeric)
returns numeric
language sql
immutable
as $function$
  select greatest(
    0.0,
    floor(
      (
        case when p_now > p_purchase
             then p_purchase + (p_now - p_purchase) / 2.0
             else p_now
        end
      ) * 10
    ) / 10
  )::numeric(4,1);
$function$;

grant execute on function app.sell_price(numeric, numeric) to authenticated;

-- ---------- injury/suspension: warn, but allow. Only `unavailable` blocks ----------
create or replace function app.squad_add_player(p_player_id uuid)
returns app.squad_players
language plpgsql
security definer
set search_path to 'app'
as $function$
declare
  v_entry app.entries;
  v_player app.players;
  v_total int;
  v_pos_count int;
  v_pos_cap int;
  v_team_count int;
  v_spent numeric;
  v_current_gw int;
  v_result app.squad_players;
begin
  select * into v_entry from app.entries where user_id = auth.uid();
  if v_entry is null then raise exception 'no_fantasy_entry'; end if;

  if not exists (select 1 from app.gameweeks where deadline_at > now()) then
    raise exception 'deadline_passed';
  end if;

  select * into v_player from app.players where id = p_player_id;
  if v_player is null then raise exception 'player_not_found'; end if;
  if v_player.status = 'unavailable' then raise exception 'player_unavailable'; end if;

  select count(*) into v_total from app.squad_players where entry_id = v_entry.id;
  if v_total >= 15 then raise exception 'squad_full'; end if;

  if exists (select 1 from app.squad_players where entry_id = v_entry.id and player_id = p_player_id) then
    raise exception 'player_already_in_squad';
  end if;

  v_pos_cap := case v_player.position
                 when 'GK' then 2
                 when 'DEF' then 5
                 when 'MID' then 5
                 when 'FWD' then 3
                 else 15
               end;

  select count(*) into v_pos_count
    from app.squad_players sp
    join app.players p on p.id = sp.player_id
   where sp.entry_id = v_entry.id and p.position = v_player.position;
  if v_pos_count >= v_pos_cap then raise exception 'position_quota_reached'; end if;

  select count(*) into v_team_count
    from app.squad_players sp
    join app.players p on p.id = sp.player_id
   where sp.entry_id = v_entry.id and p.team_id = v_player.team_id;
  if v_team_count >= 3 then raise exception 'max_3_per_team'; end if;

  select coalesce(sum(purchased_price), 0) into v_spent
    from app.squad_players where entry_id = v_entry.id;
  if v_spent + v_player.price > 100.0 then raise exception 'not_enough_budget'; end if;

  select number into v_current_gw
    from app.gameweeks
   where deadline_at > now()
   order by number
   limit 1;

  insert into app.squad_players(entry_id, player_id, purchased_price, purchased_gw)
  values (v_entry.id, p_player_id, v_player.price, coalesce(v_current_gw, 0))
  returning * into v_result;
  return v_result;
end;
$function$;

-- ---------- lineup save also records season chip usage ----------
create or replace function app.validate_and_save_lineup(
  p_gameweek_id uuid,
  p_captain uuid,
  p_vice uuid,
  p_chip app.chip_type,
  p_starters uuid[],
  p_bench uuid[]
)
returns app.lineups
language plpgsql
security definer
set search_path to 'app'
as $function$
declare
  v_entry app.entries;
  v_lineup app.lineups;
  v_chip_conflict int;
  v_squad int;
  v_gk int;
  v_def int;
  v_mid int;
  v_fwd int;
  v_union int;
  v_gw_number int;
begin
  select * into v_entry from app.entries where user_id = auth.uid();
  if v_entry is null then raise exception 'no fantasy entry'; end if;

  if not app.check_lineup_lock(p_gameweek_id, v_entry.id) then
    raise exception 'lineup locked for this gameweek';
  end if;

  select count(*) into v_squad from app.squad_players where entry_id = v_entry.id;
  if v_squad <> 15 then
    raise exception 'squad_incomplete';
  end if;

  if coalesce(array_length(p_starters, 1), 0) <> 11 then
    raise exception 'must start exactly 11 players';
  end if;
  if coalesce(array_length(p_bench, 1), 0) <> 4 then
    raise exception 'bench must be 4 players';
  end if;

  select count(distinct x) into v_union
    from unnest(p_starters || p_bench) x;

  if v_union <> 15 then
    raise exception 'lineup must use your 15 players';
  end if;
  if exists (
    select 1 from unnest(p_starters || p_bench) x
     where not exists (
       select 1 from app.squad_players sp
        where sp.entry_id = v_entry.id and sp.player_id = x
     )
  ) then
    raise exception 'lineup must use your 15 players';
  end if;

  select count(*) filter (where p.position = 'GK'),
         count(*) filter (where p.position = 'DEF'),
         count(*) filter (where p.position = 'MID'),
         count(*) filter (where p.position = 'FWD')
    into v_gk, v_def, v_mid, v_fwd
    from app.players p
   where p.id = any(p_starters);

  if v_gk <> 1 or v_def < 3 or v_def > 5 or v_mid < 2 or v_mid > 5 or v_fwd < 1 or v_fwd > 3 then
    raise exception 'invalid starting formation';
  end if;

  if not (p_captain = any(p_starters)) or not (p_vice = any(p_starters)) then
    raise exception 'captain and vice must be starters';
  end if;
  if p_captain = p_vice then
    raise exception 'captain and vice must differ';
  end if;

  if p_chip is not null then
    select count(*) into v_chip_conflict from app.lineups l
    join app.gameweeks g on g.id = l.gameweek_id
    where l.entry_id = v_entry.id and l.chip = p_chip and g.number <=
      (select number from app.gameweeks where id = p_gameweek_id);
    if v_chip_conflict > 0 then
      raise exception 'chip already used this season';
    end if;
  end if;

  insert into app.lineups (entry_id, gameweek_id, captain_player_id, vice_player_id, chip)
  values (v_entry.id, p_gameweek_id, p_captain, p_vice, p_chip)
  on conflict (entry_id, gameweek_id) do update
    set captain_player_id = excluded.captain_player_id,
        vice_player_id = excluded.vice_player_id,
        chip = excluded.chip
  returning * into v_lineup;

  delete from app.lineup_players where lineup_id = v_lineup.id;
  insert into app.lineup_players (lineup_id, player_id, is_starter, slot)
  select v_lineup.id, pl, true, row_number() over () from unnest(p_starters) pl;
  insert into app.lineup_players (lineup_id, player_id, is_starter, slot)
  select v_lineup.id, pl, false, row_number() over () from unnest(p_bench) pl;

  if p_chip is not null then
    select number into v_gw_number from app.gameweeks where id = p_gameweek_id;
    update app.entries set
      chip_wildcard_gw = case when p_chip = 'wildcard' and chip_wildcard_gw is null then v_gw_number else chip_wildcard_gw end,
      chip_bench_boost_gw = case when p_chip = 'bench_boost' and chip_bench_boost_gw is null then v_gw_number else chip_bench_boost_gw end,
      chip_triple_captain_gw = case when p_chip = 'triple_captain' and chip_triple_captain_gw is null then v_gw_number else chip_triple_captain_gw end,
      chip_free_hit_gw = case when p_chip = 'free_hit' and chip_free_hit_gw is null then v_gw_number else chip_free_hit_gw end
    where id = v_entry.id;
  end if;

  return v_lineup;
end;
$function$;

-- ---------- transfers v2 ----------
drop function if exists app.apply_transfers(jsonb);

create or replace function app.apply_transfers(
  p_transfers jsonb,
  p_chip app.chip_type default null,
  p_batch_id uuid default null,
  p_gameweek_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path to 'app'
as $function$
declare
  v_entry app.entries;
  v_gw app.gameweeks;
  v_pair jsonb;
  v_out_id uuid;
  v_in_id uuid;
  v_out app.players;
  v_in app.players;
  v_purchase numeric;
  v_work uuid[];
  v_orig uuid[];
  v_seen uuid[] := '{}';
  v_kept numeric;
  v_out_cost numeric := 0;
  v_buy_total numeric := 0;
  v_sell_total numeric := 0;
  v_sell numeric;
  v_team_id uuid;
  v_team_count int;
  v_gk int;
  v_def int;
  v_mid int;
  v_fwd int;
  v_bank int;
  v_used int;
  v_effective int;
  v_hit_setting int;
  v_hit_points int;
  v_lineup_id uuid;
  v_counterpart_id uuid;
  v_new_id uuid;
  v_chip app.chip_type;
  v_dup int;
  v_result jsonb := '[]'::jsonb;
begin
  select * into v_entry from app.entries where user_id = auth.uid();
  if v_entry is null then raise exception 'no_fantasy_entry'; end if;

  if p_gameweek_id is not null then
    select * into v_gw from app.gameweeks where id = p_gameweek_id;
  else
    select * into v_gw from app.gameweeks where deadline_at > now() order by number limit 1;
  end if;
  if v_gw is null then raise exception 'no_open_gameweek'; end if;
  if v_gw.deadline_at <= now() or v_gw.is_published then raise exception 'deadline_passed'; end if;

  if p_batch_id is not null then
    select count(*) into v_dup from app.transfers
     where entry_id = v_entry.id and batch_id = p_batch_id;
    if v_dup > 0 then
      return jsonb_build_object(
        'ok', true,
        'duplicate', true,
        'gameweek', v_gw.number,
        'hits', (select coalesce(sum(points_hit), 0) from app.transfers
                  where entry_id = v_entry.id and gameweek_id = v_gw.id)
      );
    end if;
  end if;

  if p_transfers is null or jsonb_typeof(p_transfers) <> 'array' or jsonb_array_length(p_transfers) = 0 then
    raise exception 'no_transfers';
  end if;

  select coalesce(array_agg(player_id), '{}') into v_orig
    from app.squad_players where entry_id = v_entry.id;
  if array_length(v_orig, 1) is null or array_length(v_orig, 1) <> 15 then
    raise exception 'squad_incomplete';
  end if;
  v_work := v_orig;

  select id into v_lineup_id from app.lineups
   where entry_id = v_entry.id and gameweek_id = v_gw.id limit 1;
  v_chip := coalesce(p_chip, (select chip from app.lineups where id = v_lineup_id));

  if v_chip is not null then
    if exists (
      select 1 from app.lineups l
      join app.gameweeks g on g.id = l.gameweek_id
      where l.entry_id = v_entry.id and l.chip = v_chip and g.number < v_gw.number
    ) then
      raise exception 'chip already used this season';
    end if;
  end if;

  select coalesce((value #>> '{}')::int, 4) into v_hit_setting
    from app.settings where key = 'transfer_hit';
  v_hit_setting := coalesce(v_hit_setting, 4);

  select coalesce(sum(purchased_price), 0) into v_kept
    from app.squad_players where entry_id = v_entry.id;

  -- pass 1: validate the batch against the final state and price drift
  for v_pair in select * from jsonb_array_elements(p_transfers) loop
    v_out_id := nullif(v_pair->>'out', '')::uuid;
    v_in_id := nullif(v_pair->>'in', '')::uuid;
    if v_out_id is null or v_in_id is null or v_out_id = v_in_id then
      raise exception 'invalid_transfer';
    end if;
    if v_out_id = any(v_seen) or v_in_id = any(v_seen) then
      raise exception 'invalid_transfer';
    end if;
    v_seen := v_seen || v_out_id || v_in_id;

    if not (v_out_id = any(v_work)) then raise exception 'player_out_not_in_squad'; end if;
    if v_in_id = any(v_work) then raise exception 'player_already_in_squad'; end if;

    select * into v_out from app.players where id = v_out_id;
    select * into v_in from app.players where id = v_in_id;
    if v_out is null or v_in is null then raise exception 'player_not_found'; end if;
    if v_in.status = 'unavailable' then raise exception 'player_unavailable'; end if;
    if v_out.position <> v_in.position then raise exception 'position_mismatch'; end if;

    select purchased_price into v_purchase from app.squad_players
     where entry_id = v_entry.id and player_id = v_out_id;
    v_sell := app.sell_price(v_purchase, v_out.price);

    if v_pair ? 'expected_buy_price'
       and abs(v_in.price - (v_pair->>'expected_buy_price')::numeric) > 0.05 then
      raise exception 'price_changed';
    end if;
    if v_pair ? 'expected_sell_price'
       and abs(v_sell - (v_pair->>'expected_sell_price')::numeric) > 0.05 then
      raise exception 'price_changed';
    end if;

    v_kept := v_kept - v_purchase;
    v_out_cost := v_out_cost + v_purchase;
    v_buy_total := v_buy_total + v_in.price;
    v_sell_total := v_sell_total + v_sell;

    v_work := array_remove(v_work, v_out_id);
    v_work := array_append(v_work, v_in_id);

    v_result := v_result || jsonb_build_object(
      'out', v_out_id, 'in', v_in_id, 'sell', v_sell, 'buy', v_in.price
    );
  end loop;

  -- budget: money spent on kept players + new players must fit 100m,
  -- credited with the profit/loss of the players sold this batch
  if v_kept + v_buy_total > 100.0 + (v_sell_total - v_out_cost) + 0.001 then
    raise exception 'not_enough_budget';
  end if;

  -- final squad shape
  select count(*) filter (where position = 'GK'),
         count(*) filter (where position = 'DEF'),
         count(*) filter (where position = 'MID'),
         count(*) filter (where position = 'FWD')
    into v_gk, v_def, v_mid, v_fwd
    from app.players where id = any(v_work);
  if v_gk <> 2 or v_def <> 5 or v_mid <> 5 or v_fwd <> 3 then
    raise exception 'position_quota_reached';
  end if;

  for v_team_id, v_team_count in
    select p.team_id, count(*) from app.players p
     where p.id = any(v_work) group by p.team_id
  loop
    if v_team_count > 3 then raise exception 'max_3_per_team'; end if;
  end loop;

  -- pass 2: apply
  v_bank := coalesce(v_entry.free_transfers_bank, 1);

  for v_pair in select * from jsonb_array_elements(p_transfers) loop
    v_out_id := (v_pair->>'out')::uuid;
    v_in_id := (v_pair->>'in')::uuid;

    select * into v_out from app.players where id = v_out_id;
    select * into v_in from app.players where id = v_in_id;
    select purchased_price into v_purchase from app.squad_players
     where entry_id = v_entry.id and player_id = v_out_id;
    v_sell := app.sell_price(v_purchase, v_out.price);

    delete from app.squad_players where entry_id = v_entry.id and player_id = v_out_id;
    insert into app.squad_players(entry_id, player_id, purchased_price, purchased_gw)
    values (v_entry.id, v_in_id, v_in.price, v_gw.number);

    if v_lineup_id is not null then
      update app.lineup_players set player_id = v_in_id
       where lineup_id = v_lineup_id and player_id = v_out_id;
      update app.lineups set
        captain_player_id = case when captain_player_id = v_out_id then v_in_id else captain_player_id end,
        vice_player_id = case when vice_player_id = v_out_id then v_in_id else vice_player_id end
       where id = v_lineup_id;
    end if;

    -- buying back a player sold earlier in this GW cancels both transfers
    select id into v_counterpart_id from app.transfers
     where entry_id = v_entry.id and gameweek_id = v_gw.id
       and player_in = v_out_id and player_out = v_in_id and reversed_by is null
     order by created_at desc limit 1;

    insert into app.transfers(
      entry_id, gameweek_id, player_in, player_out, points_hit,
      batch_id, buy_price, sell_price, hit
    ) values (
      v_entry.id, v_gw.id, v_in_id, v_out_id, 0,
      p_batch_id, v_in.price, v_sell, 0
    ) returning id into v_new_id;

    if v_counterpart_id is not null then
      update app.transfers set reversed_by = v_new_id where id = v_counterpart_id;
      update app.transfers set reversed_by = v_counterpart_id where id = v_new_id;
    end if;
  end loop;

  select count(*) into v_used from app.transfers
   where entry_id = v_entry.id and gameweek_id = v_gw.id and reversed_by is null;
  v_effective := v_used;
  if v_chip in ('wildcard', 'free_hit') then
    v_hit_points := 0;
  else
    v_hit_points := greatest(0, v_effective - v_bank) * v_hit_setting;
  end if;

  if v_chip is not null then
    update app.entries set
      chip_wildcard_gw = case when v_chip = 'wildcard' and chip_wildcard_gw is null then v_gw.number else chip_wildcard_gw end,
      chip_bench_boost_gw = case when v_chip = 'bench_boost' and chip_bench_boost_gw is null then v_gw.number else chip_bench_boost_gw end,
      chip_triple_captain_gw = case when v_chip = 'triple_captain' and chip_triple_captain_gw is null then v_gw.number else chip_triple_captain_gw end,
      chip_free_hit_gw = case when v_chip = 'free_hit' and chip_free_hit_gw is null then v_gw.number else chip_free_hit_gw end
    where id = v_entry.id;
    if v_lineup_id is not null then
      update app.lineups set chip = v_chip where id = v_lineup_id;
    end if;
  end if;

  -- normalize hit distribution: free bank covers the first transfers
  with ranked as (
    select id, row_number() over (order by seq) rn
    from app.transfers
    where entry_id = v_entry.id and gameweek_id = v_gw.id and reversed_by is null
  )
  update app.transfers t
     set points_hit = case when v_hit_points = 0 then 0
                           when r.rn > v_bank then v_hit_setting else 0 end
    from ranked r
   where t.id = r.id;
  update app.transfers set points_hit = 0
   where entry_id = v_entry.id and gameweek_id = v_gw.id and reversed_by is not null;

  return jsonb_build_object(
    'ok', true,
    'duplicate', false,
    'gameweek', v_gw.number,
    'transfers', v_result,
    'hits', v_hit_points,
    'used', v_effective,
    'bank', v_bank,
    'free_left', greatest(0, v_bank - v_effective),
    'chip', v_chip
  );
end;
$function$;

grant execute on function app.apply_transfers(jsonb, app.chip_type, uuid, uuid) to authenticated;