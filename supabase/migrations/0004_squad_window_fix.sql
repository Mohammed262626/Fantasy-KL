-- 0004: squad edit window
--
-- Bug: squad_add_player / squad_remove_player raised `deadline_passed`
-- whenever *any* gameweek deadline was in the past, i.e. permanently after
-- GW1. Squad edits must only be blocked when there is no open gameweek
-- (same rule as app.apply_transfers).
--
-- Also stamp `purchased_gw` with the open gameweek number instead of the
-- first gameweek of the season.

create or replace function app.squad_add_player(p_player_id uuid)
returns app.squad_players
language plpgsql
security definer
set search_path to 'app'
as $function$
declare
  v_entry app.entries;
  v_player app.players;
  v_count int;
  v_gk_count int;
  v_team_count int;
  v_spent numeric;
  v_current_gw int;
  v_result app.squad_players;
begin
  select * into v_entry from app.entries where user_id = auth.uid();
  if v_entry is null then raise exception 'no_fantasy_entry'; end if;

  -- Edits are only allowed while a gameweek window is open.
  if not exists (select 1 from app.gameweeks where deadline_at > now()) then
    raise exception 'deadline_passed';
  end if;

  select * into v_player from app.players where id = p_player_id;
  if v_player is null then raise exception 'player_not_found'; end if;
  if v_player.status <> 'available' then raise exception 'player_unavailable'; end if;

  select count(*) into v_count from app.squad_players where entry_id = v_entry.id;
  if v_count >= 7 then raise exception 'squad_full'; end if;

  if exists (select 1 from app.squad_players where entry_id = v_entry.id and player_id = p_player_id) then
    raise exception 'player_already_in_squad';
  end if;

  select count(*) into v_gk_count from app.squad_players sp
    join app.players p on p.id = sp.player_id
    where sp.entry_id = v_entry.id and p.position = 'GK';
  if v_player.position = 'GK' and v_gk_count >= 1 then
    raise exception 'max_1_goalkeeper';
  end if;

  select count(*) into v_team_count from app.squad_players sp
    join app.players p on p.id = sp.player_id
    where sp.entry_id = v_entry.id and p.team_id = v_player.team_id;
  if v_team_count >= 2 then raise exception 'max_2_per_team'; end if;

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
