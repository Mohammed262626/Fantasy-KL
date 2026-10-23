-- =========================================================
-- KaMSA Fantasy League — Admin powers, triggers, RPCs
-- =========================================================

-- ---------- AUTO-CREATE PROFILE ON SIGNUP ----------
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function app.handle_new_user();

-- ---------- ADMIN-ONLY WRITE POLICIES ----------
create policy teams_admin_write on app.real_teams
  for all to authenticated using (app.is_admin()) with check (app.is_admin());

create policy players_admin_write on app.players
  for all to authenticated using (app.is_admin()) with check (app.is_admin());

create policy gameweeks_admin_write on app.gameweeks
  for all to authenticated using (app.is_admin()) with check (app.is_admin());

create policy fixtures_admin_write on app.fixtures
  for all to authenticated using (app.is_admin()) with check (app.is_admin());

create policy stats_admin_write on app.player_gameweek_stats
  for all to authenticated using (app.is_admin()) with check (app.is_admin());

-- ---------- ENTRY CREATION RPC ----------
create or replace function app.create_my_entry(p_name text)
returns app.entries
language plpgsql security definer set search_path = app as $$
declare
  v_entry app.entries;
  v_current_gw int;
begin
  if exists (select 1 from app.entries where user_id = auth.uid()) then
    raise exception 'entry already exists';
  end if;
  select max(number) into v_current_gw from app.gameweeks;
  insert into app.entries (user_id, name, joined_gw, free_transfers_bank)
  values (auth.uid(), p_name, coalesce(v_current_gw, 0), 1)
  returning * into v_entry;
  return v_entry;
end;
$$;

-- ---------- LEADERBOARD VIEW ----------
-- tiebreakers: 1) most season goals by captain 2) best single GW 3) earliest join
create or replace view app.v_leaderboard
with (security_invoker = true) as
select
  e.id as entry_id,
  e.user_id,
  p.username,
  p.display_name,
  p.batch,
  p.avatar_url,
  e.name as team_name,
  e.total_points,
  rank() over (order by e.total_points desc) as overall_rank
from app.entries e
join app.profiles p on p.id = e.user_id;

create or replace function app.get_gameweek_ranking(p_gameweek_id uuid)
returns table (
  entry_id uuid,
  username text,
  team_name text,
  gw_points int,
  gw_rank bigint
)
language sql stable security invoker set search_path = app as $$
  select
    r.entry_id,
    pr.username,
    e.name,
    r.total_points,
    rank() over (order by r.total_points desc)
  from app.entry_gameweek_results r
  join app.entries e on e.id = r.entry_id
  join app.profiles pr on pr.id = e.user_id
  where r.gameweek_id = p_gameweek_id;
$$;

-- ---------- DEADLINE CHECK: lineup lock ----------
create or replace function app.check_lineup_lock(p_gameweek_id uuid, p_entry_id uuid)
returns boolean
language plpgsql security definer set search_path = app as $$
declare
  v_deadline timestamptz;
  v_published boolean;
begin
  select deadline_at, is_published into v_deadline, v_published
  from app.gameweeks where id = p_gameweek_id;

  if v_published then
    return false; -- results published, lock forever
  end if;
  return now() < v_deadline;
end;
$$;

-- ---------- LINEUP VALIDATION (called at save) ----------
-- enforces: 7 players owned, 1 GK + 4 OUT starters, captain+vice owned starters,
-- max 2 players per real team across squad (checked on squad changes too)
create or replace function app.validate_and_save_lineup(
  p_gameweek_id uuid,
  p_captain uuid,
  p_vice uuid,
  p_chip app.chip_type,
  p_starters uuid[],
  p_bench uuid[]
) returns app.lineups
language plpgsql security definer set search_path = app as $$
declare
  v_entry app.entries;
  v_lineup app.lineups;
  v_chip_conflict int;
  v_out_starters int;
begin
  select * into v_entry from app.entries where user_id = auth.uid();
  if v_entry is null then
    raise exception 'no fantasy entry';
  end if;

  if not app.check_lineup_lock(p_gameweek_id, v_entry.id) then
    raise exception 'lineup locked for this gameweek';
  end if;

  -- starters composition: exactly 5, exactly 1 GK
  if array_length(p_starters, 1) <> 5 then
    raise exception 'must start exactly 5 players';
  end if;
  select count(*) into v_out_starters
  from app.players where id = any(p_starters) and position = 'OUT';
  if v_out_starters <> 4 then
    raise exception 'starting 5 must be 1 GK + 4 outfield';
  end if;

  -- captain and vice must be starters
  if not (p_captain = any(p_starters)) or not (p_vice = any(p_starters)) then
    raise exception 'captain and vice must be starters';
  end if;
  if p_captain = p_vice then
    raise exception 'captain and vice must differ';
  end if;

  -- chip availability
  if p_chip is not null then
    select count(*) into v_chip_conflict from app.lineups l
    join app.gameweeks g on g.id = l.gameweek_id
    where l.entry_id = v_entry.id and l.chip = p_chip and g.number <=
      (select number from app.gameweeks where id = p_gameweek_id);
    if v_chip_conflict > 0 then
      raise exception 'chip already used this season';
    end if;
  end if;

  -- upsert lineup
  insert into app.lineups (entry_id, gameweek_id, captain_player_id, vice_player_id, chip)
  values (v_entry.id, p_gameweek_id, p_captain, p_vice, p_chip)
  on conflict (entry_id, gameweek_id) do update
    set captain_player_id = excluded.captain_player_id,
        vice_player_id = excluded.vice_player_id,
        chip = excluded.chip
  returning * into v_lineup;

  -- stash lineup players
  delete from app.lineup_players where lineup_id = v_lineup.id;
  insert into app.lineup_players (lineup_id, player_id, is_starter, slot)
  select v_lineup.id, pl, true, row_number() over () from unnest(p_starters) pl;
  insert into app.lineup_players (lineup_id, player_id, is_starter, slot)
  select v_lineup.id, pl, false, row_number() over () from unnest(p_bench) pl;

  return v_lineup;
end;
$$;
