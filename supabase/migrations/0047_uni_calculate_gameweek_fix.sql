-- =========================================================
-- 0047 — fix uni_calculate_gameweek for squads with no snapshot
-- =========================================================
-- 0045 rewrote uni_calculate_gameweek to score from the frozen lineup
-- (`uni_score_squad`). It selected three columns but listed four INTO targets:
--
--   select f.base_points, f.points_hit, f.auto_subs
--     into v_base, v_hits, v_auto, v_found   -- 3 columns, 4 variables
--
-- `v_found` therefore never received the row-found flag: when a squad had no
-- snapshot for the gameweek (no row), `v_found` was NULL, `not v_found` is NULL
-- and the guard fell through, so the function tried to insert NULL results and
-- aborted with a not-null violation. Because some squads have no picks in a
-- given gameweek, the very first calculation failed. Fix: select into the three
-- values and use the implicit FOUND flag.

create or replace function public.uni_calculate_gameweek(p_gw uuid)
returns int
language plpgsql
security definer
set search_path = app, public, auth
as $$
declare
  v_finished boolean;
  v_squad uuid;
  v_base int;
  v_hits int;
  v_auto int;
begin
  if not app.is_admin() then
    raise exception 'not_admin';
  end if;

  select is_finished into v_finished
  from public.uni_gameweeks where id = p_gw;
  if not found then raise exception 'gw_not_found'; end if;
  -- Recalculation is allowed: results are upserted below. Only the first
  -- run closes the gameweek.

  -- Make sure this gameweek's lineups are frozen (no-op once snapshotted).
  perform public.uni_snapshot_due_picks();

  -- 1. score every stat line (player points, no captain)
  update public.uni_player_stats st
  set points =
    case when st.minutes <= 0 then 0
         else case when st.minutes >= 60 then 2 else 1 end
    end
    + st.goals * (case p.position
        when 'GK' then 6 when 'DEF' then 6 when 'MID' then 5 else 4 end)
    + st.assists * 3
    + case when st.clean_sheet then
        case p.position when 'GK' then 4 when 'DEF' then 4 when 'MID' then 1 else 0 end
      else 0 end
    - st.yellow_cards
    - st.red_cards * 3
  from public.uni_players p
  where p.id = st.player_id and st.gameweek_id = p_gw;

  -- 2. build each squad result from the frozen lineup (captain x2, auto-subs,
  -- hits). Squads with no snapshot for this gameweek were not in it.
  for v_squad in select id from public.uni_squads loop
    select f.base_points, f.points_hit, f.auto_subs
      into v_base, v_hits, v_auto
    from public.uni_score_squad(p_gw, v_squad) f;
    if not found then continue; end if;

    insert into public.uni_squad_results
      (gameweek_id, squad_id, base_points, points_hit, total_points, auto_subs, calculated_at)
    values (p_gw, v_squad, v_base, v_hits, v_base - v_hits, v_auto, now())
    on conflict (gameweek_id, squad_id) do update
    set base_points = excluded.base_points,
        points_hit = excluded.points_hit,
        total_points = excluded.total_points,
        auto_subs = excluded.auto_subs,
        calculated_at = now();
  end loop;

  -- 3. on the first run only: close this GW. is_current is (re)pointed at the
  -- gameweek that is actually open by uni_advance_gameweeks(), and the weekly
  -- free transfer is granted there — at the deadline, not here. Leaving
  -- is_current in place lets the advance see the transition if it had not run.
  if not v_finished then
    update public.uni_gameweeks
    set is_finished = true
    where id = p_gw;

    perform public.uni_advance_gameweeks();
  end if;

  return (select count(*) from public.uni_squad_results where gameweek_id = p_gw);
end;
$$;

revoke all on function public.uni_calculate_gameweek(uuid) from public;
grant execute on function public.uni_calculate_gameweek(uuid) to authenticated;
