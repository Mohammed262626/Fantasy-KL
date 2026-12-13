-- =========================================================
-- 0052 — Match admin: a clean sheet needs 60 minutes
-- =========================================================
-- 0049 wrote `clean_sheet = true` for every line-up row of the team that
-- conceded nothing, including 0-minute substitutes. `uni_calculate_gameweek`
-- pays 4 (GK/DEF) or 1 (MID) for that flag without looking at minutes, so an
-- unused bench player would have scored points. The rest of the app already
-- enforces "clean sheet needs at least 60 minutes" (Admin > Stats), so recalc
-- now does the same.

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

  -- Nothing is derived before kick-off: saving the line-ups must not create
  -- zero-minute stat rows for the gameweek (they would show up in the stats
  -- tables before the match has even started).
  if v_has_lineup and (v_end > 0 or v_published) then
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

      -- A clean sheet needs a full hour on the pitch, the same rule the
      -- admin stats editor enforces (an unused substitute must not bank 4).
      v_cs := v_minutes >= 60 and case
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
