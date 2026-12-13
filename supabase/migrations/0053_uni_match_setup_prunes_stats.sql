-- =========================================================
-- 0053 — Match admin: drop stale stats when a line-up is corrected
-- =========================================================
-- `uni_match_admin_setup` replaces a club's XI/bench wholesale. Players that
-- were in the previous line-up but are not in the new one kept their derived
-- `uni_player_stats` row (minutes, goals, clean sheet), so their points stayed
-- in the gameweek even though they are no longer part of the match. Setup now
-- removes the stat rows of dropped players before writing the new line-up; the
-- recalc at the end re-derives everyone who stayed.

create or replace function public.uni_match_admin_setup(
  p_fixture uuid,
  p_club uuid,
  p_starters uuid[],
  p_bench uuid[],
  p_captain uuid default null
) returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_home uuid;
  v_away uuid;
  v_published boolean;
  v_id uuid;
  v_pos text;
  v_gk int := 0;
  v_slot int := 0;
  i int;
begin
  if not app.is_admin() then raise exception 'not_admin'; end if;

  select home_club_id, away_club_id into v_home, v_away
  from public.uni_fixtures where id = p_fixture;
  if v_home is null then raise exception 'fixture_not_found'; end if;
  if p_club not in (v_home, v_away) then raise exception 'club_not_in_fixture'; end if;

  select is_published into v_published from public.uni_match_state where fixture_id = p_fixture;
  if coalesce(v_published, false) then raise exception 'match_published'; end if;

  if coalesce(array_length(p_starters, 1), 0) <> 11 then
    raise exception 'starters_must_be_11';
  end if;
  if (select count(distinct x) from unnest(p_starters) x) <> 11 then
    raise exception 'duplicate_starter';
  end if;
  if p_bench is not null
     and (select count(distinct x) from unnest(p_bench) x) <> array_length(p_bench, 1) then
    raise exception 'duplicate_bench';
  end if;

  -- every player must belong to the club and not repeat across XI/bench
  foreach v_id in array p_starters loop
    select position into v_pos from public.uni_players where id = v_id and club_id = p_club;
    if v_pos is null then raise exception 'starter_not_in_club'; end if;
    if p_bench is not null and v_id = any(p_bench) then raise exception 'player_twice'; end if;
    if v_pos = 'GK' then v_gk := v_gk + 1; end if;
  end loop;
  if v_gk <> 1 then raise exception 'must_have_one_keeper'; end if;

  if p_bench is not null then
    foreach v_id in array p_bench loop
      if not exists (select 1 from public.uni_players where id = v_id and club_id = p_club) then
        raise exception 'bench_not_in_club';
      end if;
    end loop;
  end if;

  -- Any player dropped from this club's XI/bench loses the stat row that the
  -- previous line-up derived, so a corrected line-up cannot leave stale
  -- minutes/goals behind in `uni_player_stats`. Retained players are re-derived
  -- by the recalc at the end of this function.
  delete from public.uni_player_stats s
  where s.gameweek_id = (select gameweek_id from public.uni_fixtures where id = p_fixture)
    and s.player_id in (
      select l.player_id from public.uni_match_lineups l
      where l.fixture_id = p_fixture and l.club_id = p_club
    )
    and s.player_id <> all (
      coalesce(p_starters, '{}'::uuid[]) || coalesce(p_bench, '{}'::uuid[])
    );

  delete from public.uni_match_lineups where fixture_id = p_fixture and club_id = p_club;

  -- starters: slot is the order within their position row
  v_slot := 0;
  foreach v_id in array p_starters loop
    select position into v_pos from public.uni_players where id = v_id;
    -- order rows GK -> DEF -> MID -> FWD so the pitch renders predictably
    v_slot := v_slot + 1;
    insert into public.uni_match_lineups
      (fixture_id, club_id, player_id, is_starter, slot, bench_order, is_captain)
    values (p_fixture, p_club, v_id, true, v_slot, null, coalesce(p_captain = v_id, false));
  end loop;

  if p_bench is not null then
    i := 0;
    foreach v_id in array p_bench loop
      i := i + 1;
      insert into public.uni_match_lineups
        (fixture_id, club_id, player_id, is_starter, slot, bench_order, is_captain)
      values (p_fixture, p_club, v_id, false, 0, i, false);
    end loop;
  end if;

  -- ensure a state row exists so the clock/phase is ready
  insert into public.uni_match_state (fixture_id) values (p_fixture)
  on conflict (fixture_id) do nothing;

  perform public.uni_match_recalc(p_fixture);
end;
$$;
