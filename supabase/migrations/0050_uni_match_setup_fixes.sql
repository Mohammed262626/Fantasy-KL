-- =========================================================
-- 0050 — Match admin: optional captain + score only when both XIs are in
-- =========================================================
-- Two fixes found while smoke-testing 0049 on real fixtures:
--
--  1. `uni_match_admin_setup` inserted `p_captain = v_id` directly, which is
--     SQL NULL when no captain is chosen, violating the NOT NULL constraint on
--     `uni_match_lineups.is_captain`. The editor lets the captain be optional,
--     so it must coalesce to false.
--  2. `uni_match_recalc` wrote the team score and flipped the fixture status as
--     soon as *one* club had a line-up, and it wrote 0–0 while the match was
--     still in setup. In the fixtures list a scheduled match would then look
--     like a 0–0 result. The score is now only written once both XIs exist, and
--     goals stay NULL until the match actually kicks off.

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

create or replace function public.uni_match_recalc(p_fixture uuid)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_gw        uuid;
  v_home      uuid;
  v_away      uuid;
  v_status    text;
  v_phase     text;
  v_clock     int;
  v_published boolean;
  v_end       int;
  v_home_goals int;
  v_away_goals int;
  v_has_lineup boolean;
  v_has_events boolean;
  v_home_lineup boolean;
  v_away_lineup boolean;
  v_started boolean;
  r            record;
  v_start      int;
  v_off        int;
  v_finish     int;
  v_minutes    int;
  v_goals      int;
  v_assists    int;
  v_yellow     int;
  v_red        int;
  v_cs         boolean;
begin
  select gameweek_id, home_club_id, away_club_id, status
    into v_gw, v_home, v_away, v_status
    from public.uni_fixtures where id = p_fixture;
  if v_gw is null then
    raise exception 'fixture_not_found';
  end if;

  select phase, clock, is_published
    into v_phase, v_clock, v_published
    from public.uni_match_state where fixture_id = p_fixture;
  if v_phase is null then
    v_phase := 'setup';
    v_clock := 0;
    v_published := false;
  end if;

  v_end := public.uni_match_end_minute(v_phase, v_clock);

  -- Team score: a goal credits its own team; an own goal credits the other.
  select
    count(*) filter (where kind = 'goal' and club_id = v_home)
      + count(*) filter (where kind = 'owngoal' and club_id = v_away),
    count(*) filter (where kind = 'goal' and club_id = v_away)
      + count(*) filter (where kind = 'owngoal' and club_id = v_home)
    into v_home_goals, v_away_goals
    from public.uni_match_events where fixture_id = p_fixture;

  select exists(select 1 from public.uni_match_lineups where fixture_id = p_fixture)
    into v_has_lineup;
  select exists(select 1 from public.uni_match_events where fixture_id = p_fixture)
    into v_has_events;

  if v_has_lineup then
    for r in
      select l.player_id, l.club_id, l.is_starter
      from public.uni_match_lineups l
      where l.fixture_id = p_fixture
    loop
      -- when the player was on the pitch
      if r.is_starter then
        v_start := 0;
      else
        select e.minute into v_start
        from public.uni_match_events e
        where e.fixture_id = p_fixture and e.kind = 'sub'
          and e.sub_in_player_id = r.player_id
        order by e.minute, e.created_at
        limit 1;
      end if;

      -- when the player left (subbed off / sent off), else the final whistle
      select min(e.minute) into v_off
      from public.uni_match_events e
      where e.fixture_id = p_fixture and e.player_id = r.player_id
        and e.kind in ('sub', 'red', 'yellow2');

      if v_start is null then
        v_minutes := 0;
      else
        v_finish := coalesce(v_off, v_end);
        v_minutes := greatest(least(v_finish, 90) - least(v_start, 90), 0);
      end if;

      select count(*) into v_goals
      from public.uni_match_events
      where fixture_id = p_fixture and kind = 'goal' and player_id = r.player_id;

      select count(*) into v_assists
      from public.uni_match_events
      where fixture_id = p_fixture and assist_player_id = r.player_id;

      select count(*) into v_yellow
      from public.uni_match_events
      where fixture_id = p_fixture and kind = 'yellow' and player_id = r.player_id;

      select count(*) into v_red
      from public.uni_match_events
      where fixture_id = p_fixture and kind in ('red', 'yellow2')
        and player_id = r.player_id;

      v_cs := case
        when r.club_id = v_home then v_away_goals = 0
        when r.club_id = v_away then v_home_goals = 0
        else false
      end;

      insert into public.uni_player_stats
        (gameweek_id, player_id, minutes, goals, assists, clean_sheet,
         yellow_cards, red_cards, points)
      values
        (v_gw, r.player_id, v_minutes, v_goals, v_assists, v_cs,
         v_yellow, v_red, 0)
      on conflict (gameweek_id, player_id) do update
      set minutes      = excluded.minutes,
          goals        = excluded.goals,
          assists      = excluded.assists,
          clean_sheet  = excluded.clean_sheet,
          yellow_cards = excluded.yellow_cards,
          red_cards    = excluded.red_cards;
      -- points are intentionally left for uni_calculate_gameweek so the
      -- gameweek button stays the single source of scored points.
    end loop;
  end if;

  -- Reflect the score/status on the fixture, but never resurrect a postponed
  -- or cancelled match.
  select
    exists(select 1 from public.uni_match_lineups
           where fixture_id = p_fixture and club_id = v_home),
    exists(select 1 from public.uni_match_lineups
           where fixture_id = p_fixture and club_id = v_away)
    into v_home_lineup, v_away_lineup;
  v_started := v_published or v_phase <> 'setup';

  -- Only publish a score once both XIs are in place, and only after kick-off:
  -- a fixture still in setup keeps NULL goals so the app shows the kickoff time.
  if v_home_lineup and v_away_lineup
     and v_status not in ('postponed', 'cancelled') then
    update public.uni_fixtures
    set home_goals = case when v_started then v_home_goals end,
        away_goals = case when v_started then v_away_goals end,
        status = case
          when v_published then 'played'
          when v_phase in ('first', 'half', 'second') then 'live'
          when v_phase = 'full' then 'played'
          else 'scheduled'
        end
    where id = p_fixture;
  end if;
end;
$$;
