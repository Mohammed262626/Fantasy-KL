-- 0005: FPL-style 15-player squads and 11+4 lineups
--
-- Rules implemented (mirroring FPL):
--   Squad   : exactly 2 GK / 5 DEF / 5 MID / 3 FWD  (15 total)
--   Starting: exactly 1 GK, 3-5 DEF, 2-5 MID, 1-3 FWD (11 total)
--   Bench   : the 4 remaining squad players, in priority order
--   Captain and vice-captain must start (and differ)
--   Budget  : £100.0m for the 15, max 3 players per real team
--
-- NOTE: positions are assigned by a documented draft rule (see below).
-- They are game data, not match stats — edit any player's position with a
-- single UPDATE once the real rosters are confirmed.

-- 1. Position vocabulary -----------------------------------------------------
alter type app.position add value if not exists 'DEF';
alter type app.position add value if not exists 'MID';
alter type app.position add value if not exists 'FWD';

-- 2. Draft position classification ------------------------------------------
-- Per team, outfielders by descending price:
--   top 2 -> FWD, next 4 -> MID, remaining 4 -> DEF.
-- (Assumption: the priciest attackers are forwards. Replace with real data.)
with ranked as (
  select p.id,
         p.team_id,
         row_number() over (partition by p.team_id order by p.price desc, p.name) as rn
  from app.players p
  where p.position = 'OUT'
)
update app.players p
   set position = case
                    when r.rn <= 2 then 'FWD'::app.position
                    when r.rn <= 6 then 'MID'::app.position
                    else 'DEF'::app.position
                  end
  from ranked r
 where p.id = r.id;

-- 3. Squad RPCs --------------------------------------------------------------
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
  if v_player.status <> 'available' then raise exception 'player_unavailable'; end if;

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

create or replace function app.squad_remove_player(p_player_id uuid)
returns void
language plpgsql
security definer
set search_path to 'app'
as $function$
begin
  if not exists (select 1 from app.gameweeks where deadline_at > now()) then
    raise exception 'deadline_passed';
  end if;
  delete from app.squad_players sp
  where sp.player_id = p_player_id
    and sp.entry_id in (select id from app.entries where user_id = auth.uid());
end;
$function$;

-- 4. Lineup validation -------------------------------------------------------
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
begin
  select * into v_entry from app.entries where user_id = auth.uid();
  if v_entry is null then
    raise exception 'no fantasy entry';
  end if;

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

  -- starters + bench must be disjoint and cover the whole squad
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

  return v_lineup;
end;
$function$;

-- 5. Transfers: exact position match + 15-man squad --------------------------
create or replace function app.apply_transfers(p_transfers jsonb)
returns jsonb
language plpgsql
security definer
set search_path to 'app'
as $function$
declare
  v_entry app.entries;
  v_gw app.gameweeks;
  v_pair jsonb;
  v_out app.players;
  v_in app.players;
  v_out_id uuid;
  v_in_id uuid;
  v_squad_ids uuid[];
  v_spent numeric;
  v_used int;
  v_bank int;
  v_ordinal int;
  v_hit int;
  v_hits int := 0;
  v_team_count int;
  v_lineup_id uuid;
  v_result jsonb := '[]'::jsonb;
begin
  select * into v_entry from app.entries where user_id = auth.uid();
  if v_entry is null then raise exception 'no_fantasy_entry'; end if;

  select * into v_gw from app.gameweeks
   where deadline_at > now() order by number limit 1;
  if v_gw is null then raise exception 'no_open_gameweek'; end if;

  if p_transfers is null or jsonb_typeof(p_transfers) <> 'array' or jsonb_array_length(p_transfers) = 0 then
    raise exception 'no_transfers';
  end if;

  select coalesce(array_agg(player_id), '{}') into v_squad_ids
    from app.squad_players where entry_id = v_entry.id;
  if array_length(v_squad_ids, 1) is null or array_length(v_squad_ids, 1) <> 15 then
    raise exception 'squad_incomplete';
  end if;

  select count(*) into v_used from app.transfers
   where entry_id = v_entry.id and gameweek_id = v_gw.id;
  v_bank := coalesce(v_entry.free_transfers_bank, 1);
  v_ordinal := v_used;

  select id into v_lineup_id from app.lineups
   where entry_id = v_entry.id and gameweek_id = v_gw.id limit 1;

  for v_pair in select * from jsonb_array_elements(p_transfers) loop
    v_out_id := nullif(v_pair->>'out', '')::uuid;
    v_in_id  := nullif(v_pair->>'in', '')::uuid;
    if v_out_id is null or v_in_id is null then raise exception 'invalid_transfer'; end if;
    if v_out_id = v_in_id then raise exception 'invalid_transfer'; end if;

    if not (v_out_id = any(v_squad_ids)) then raise exception 'player_out_not_in_squad'; end if;
    if v_in_id = any(v_squad_ids) then raise exception 'player_already_in_squad'; end if;

    select * into v_out from app.players where id = v_out_id;
    select * into v_in from app.players where id = v_in_id;
    if v_out is null or v_in is null then raise exception 'player_not_found'; end if;
    if v_in.status <> 'available' then raise exception 'player_unavailable'; end if;
    if v_out.position <> v_in.position then
      raise exception 'position_mismatch';
    end if;

    select count(*) into v_team_count
      from app.squad_players sp join app.players p on p.id = sp.player_id
     where sp.entry_id = v_entry.id and p.team_id = v_in.team_id and sp.player_id <> v_out_id;
    if v_team_count >= 3 then raise exception 'max_3_per_team'; end if;

    delete from app.squad_players where entry_id = v_entry.id and player_id = v_out_id;
    insert into app.squad_players(entry_id, player_id, purchased_price, purchased_gw)
    values (v_entry.id, v_in_id, v_in.price, v_gw.number);
    v_squad_ids := array_remove(v_squad_ids, v_out_id);
    v_squad_ids := array_append(v_squad_ids, v_in_id);

    v_ordinal := v_ordinal + 1;
    v_hit := case when v_ordinal > v_bank then 2 else 0 end;
    v_hits := v_hits + v_hit;

    insert into app.transfers(entry_id, gameweek_id, player_in, player_out, points_hit)
    values (v_entry.id, v_gw.id, v_in_id, v_out_id, v_hit);

    if v_lineup_id is not null then
      update app.lineup_players set player_id = v_in_id
       where lineup_id = v_lineup_id and player_id = v_out_id;
      update app.lineups set
        captain_player_id = case when captain_player_id = v_out_id then v_in_id else captain_player_id end,
        vice_player_id    = case when vice_player_id    = v_out_id then v_in_id else vice_player_id    end
       where id = v_lineup_id;
    end if;

    v_result := v_result || jsonb_build_object('out', v_out_id, 'in', v_in_id, 'hit', v_hit);
  end loop;

  select coalesce(sum(purchased_price), 0) into v_spent
    from app.squad_players where entry_id = v_entry.id;
  if v_spent > 100.0 then raise exception 'not_enough_budget'; end if;

  return jsonb_build_object(
    'ok', true,
    'gameweek', v_gw.number,
    'transfers', v_result,
    'hits', v_hits,
    'used_before', v_used,
    'bank', v_bank
  );
end;
$function$;
