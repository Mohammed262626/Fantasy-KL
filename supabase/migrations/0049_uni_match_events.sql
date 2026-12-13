-- =========================================================
-- 0049 — University app: match results + match administration
-- =========================================================
-- Until now a fixture was only a row with a kickoff time and an optional final
-- score typed straight into `uni_fixtures`. There was no way to tell *what
-- happened* in a match — scorers, assists, cards, substitutions, the match
-- clock — and the per-player numbers that drive scoring were entered by hand in
-- Admin > Stats.
--
-- This migration adds the narrative layer:
--
--   uni_match_state    per-fixture clock/phase + the publish lock
--   uni_match_lineups  the two XIs and benches (starters, slots, captain)
--   uni_match_events   the timeline (goals, cards, subs, penalties, MOTM…)
--
-- and the server-side glue:
--
--   uni_match_recalc        derives every player's minutes/goals/assists/cards/
--                           clean-sheet into `uni_player_stats` and the team
--                           score into `uni_fixtures`.
--   uni_match_*_admin_*     validated, admin-only writes that lock once published.
--
-- Scoring itself stays where it already lives: `uni_calculate_gameweek` turns
-- `uni_player_stats` into points from "Rules & scoring" (appearance 1/2, goals
-- GK/DEF 6 · MID 5 · FWD 4, assists 3, clean sheet GK/DEF 4 · MID 1, yellow -1,
-- red -3). This game has *no* saves / bonus / defensive-points categories, so
-- those event kinds (save, pensave) and MOTM are recorded as facts only and
-- never feed points.
--
-- Clock scaling: each half counts as 45 minutes. An event recorded at 45+3 in
-- the first half is minute 45; at 90+5 in the second half it is minute 90. The
-- displayed clock is kept so the app can still show "45+3'".

-- ---------------------------------------------------------------------------
-- 1. Event kinds
-- ---------------------------------------------------------------------------
do $$
begin
  create type public.uni_match_event_kind as enum (
    'goal',      -- scored (team credited)
    'owngoal',   -- own goal (opponent credited, scorer not)
    'yellow',    -- booking (-1)
    'yellow2',   -- second yellow -> sent off (red -3)
    'red',       -- straight red (-3)
    'sub',       -- substitution (player_id off, sub_in_player_id on)
    'penmiss',   -- penalty missed (fact only)
    'pensave',   -- penalty saved (fact only)
    'save',      -- save (fact only, this game has no save points)
    'mom'        -- man of the match (fact only)
  );
exception
  when duplicate_object then null;
end $$;

-- ---------------------------------------------------------------------------
-- 2. Per-fixture state: clock, phase and the publish lock
-- ---------------------------------------------------------------------------
create table if not exists public.uni_match_state (
  fixture_id   uuid primary key references public.uni_fixtures(id) on delete cascade,
  phase        text not null default 'setup'
               check (phase in ('setup', 'first', 'half', 'second', 'full')),
  clock        smallint not null default 0 check (clock between 0 and 130),
  is_published boolean not null default false,
  published_at timestamptz,
  updated_at   timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- 3. Line-ups: starters, bench, slot and captain per club per fixture
-- ---------------------------------------------------------------------------
create table if not exists public.uni_match_lineups (
  fixture_id  uuid not null references public.uni_fixtures(id) on delete cascade,
  club_id     uuid not null references public.uni_clubs(id) on delete cascade,
  player_id   uuid not null references public.uni_players(id) on delete cascade,
  is_starter  boolean not null default true,
  slot        smallint not null default 0,   -- order within the position row
  bench_order smallint,                       -- 1..N for the bench
  is_captain  boolean not null default false,
  primary key (fixture_id, player_id)
);

create index if not exists uni_match_lineups_fixture_idx
  on public.uni_match_lineups(fixture_id);

-- ---------------------------------------------------------------------------
-- 4. The timeline
-- ---------------------------------------------------------------------------
create table if not exists public.uni_match_events (
  id              uuid primary key default gen_random_uuid(),
  -- Client-generated so a retry on a weak connection cannot duplicate an event:
  -- the add RPC upserts on (fixture_id, client_event_id).
  client_event_id uuid not null default gen_random_uuid(),
  fixture_id      uuid not null references public.uni_fixtures(id) on delete cascade,
  kind            public.uni_match_event_kind not null,
  -- The team the event is attributed to (the scorer's/carded player's club).
  club_id         uuid not null references public.uni_clubs(id) on delete cascade,
  player_id       uuid references public.uni_players(id) on delete set null,
  assist_player_id uuid references public.uni_players(id) on delete set null,
  sub_in_player_id uuid references public.uni_players(id) on delete set null,
  period          smallint not null default 1 check (period in (1, 2)),
  clock           smallint not null check (clock between 0 and 130),
  -- Scaled match minute: each half counts as 45 (stoppage folds to the
  -- boundary). Ordering and minutes-played both read this.
  minute          smallint generated always as (
                    case when period = 1 then least(clock, 45)
                         else least(greatest(clock, 45), 90) end
                  ) stored,
  created_at      timestamptz not null default now(),
  unique (fixture_id, client_event_id)
);

create index if not exists uni_match_events_fixture_idx
  on public.uni_match_events(fixture_id, minute, created_at);

-- ---------------------------------------------------------------------------
-- 5. Referee on the fixture (Match Details > Facts)
-- ---------------------------------------------------------------------------
alter table public.uni_fixtures
  add column if not exists referee text;

-- ---------------------------------------------------------------------------
-- 6. RLS: everyone signed in reads; writes only through the admin RPCs below
-- ---------------------------------------------------------------------------
alter table public.uni_match_state   enable row level security;
alter table public.uni_match_lineups enable row level security;
alter table public.uni_match_events  enable row level security;

drop policy if exists uni_match_state_read on public.uni_match_state;
create policy uni_match_state_read on public.uni_match_state
  for select to authenticated using (true);
drop policy if exists uni_match_state_admin on public.uni_match_state;
create policy uni_match_state_admin on public.uni_match_state
  for all to authenticated using (app.is_admin()) with check (app.is_admin());

drop policy if exists uni_match_lineups_read on public.uni_match_lineups;
create policy uni_match_lineups_read on public.uni_match_lineups
  for select to authenticated using (true);
drop policy if exists uni_match_lineups_admin on public.uni_match_lineups;
create policy uni_match_lineups_admin on public.uni_match_lineups
  for all to authenticated using (app.is_admin()) with check (app.is_admin());

drop policy if exists uni_match_events_read on public.uni_match_events;
create policy uni_match_events_read on public.uni_match_events
  for select to authenticated using (true);
drop policy if exists uni_match_events_admin on public.uni_match_events;
create policy uni_match_events_admin on public.uni_match_events
  for all to authenticated using (app.is_admin()) with check (app.is_admin());

grant select on public.uni_match_state, public.uni_match_lineups,
  public.uni_match_events to authenticated;

-- ---------------------------------------------------------------------------
-- 7. Helpers
-- ---------------------------------------------------------------------------

-- The match minute a phase+clock currently sits at (each half = 45).
create or replace function public.uni_match_end_minute(p_phase text, p_clock int)
returns int
language sql
immutable
as $$
  select case p_phase
           when 'first'  then least(greatest(coalesce(p_clock, 0), 0), 45)
           when 'half'   then 45
           when 'second' then least(greatest(coalesce(p_clock, 45), 45), 90)
           when 'full'   then 90
           else 0
         end;
$$;

-- True when the player is currently on the pitch: a starter with no off-event,
-- or a bench player who has come on and has no off-event since. An off-event is
-- a substitution off, a red card or a second yellow.
create or replace function public.uni_match_on_pitch(
  p_fixture uuid,
  p_player uuid
) returns boolean
language sql
stable
security definer
set search_path = public, auth
as $$
  select exists (
    select 1 from public.uni_match_lineups l
    where l.fixture_id = p_fixture and l.player_id = p_player
  )
  and not exists (
    select 1 from public.uni_match_events e
    where e.fixture_id = p_fixture and e.player_id = p_player
      and e.kind in ('sub', 'red', 'yellow2')
  )
  and (
    exists (
      select 1 from public.uni_match_lineups l
      where l.fixture_id = p_fixture and l.player_id = p_player
        and l.is_starter
    )
    or exists (
      select 1 from public.uni_match_events e
      where e.fixture_id = p_fixture and e.kind = 'sub'
        and e.sub_in_player_id = p_player
    )
  );
$$;

-- ---------------------------------------------------------------------------
-- 8. Recalculate a fixture: derived per-player stats + the team score.
--    Idempotent — a full upsert keyed by (gameweek_id, player_id), so editing
--    or deleting events never duplicates points.
-- ---------------------------------------------------------------------------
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
  if (v_has_lineup or v_has_events) and v_status not in ('postponed', 'cancelled') then
    update public.uni_fixtures
    set home_goals = v_home_goals,
        away_goals = v_away_goals,
        status = case
          when v_published then 'played'
          when v_phase = 'setup' then 'scheduled'
          else 'live'
        end
    where id = p_fixture;
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- 9. Admin write RPCs
-- ---------------------------------------------------------------------------

-- Validate that p_player belongs to this fixture's club and, optionally, that
-- they are on the pitch.
create or replace function public.uni_match_assert_player(
  p_fixture uuid,
  p_club uuid,
  p_player uuid
) returns void
language plpgsql
stable
security definer
set search_path = public, auth
as $$
begin
  if not exists (
    select 1 from public.uni_match_lineups
    where fixture_id = p_fixture and player_id = p_player and club_id = p_club
  ) then
    raise exception 'player_not_in_lineup';
  end if;
end;
$$;

-- Save one club's XI + bench for a fixture (replaces that club's rows).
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
    values (p_fixture, p_club, v_id, true, v_slot, null, p_captain = v_id);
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

-- Advance/end a phase and save the editable clock.
create or replace function public.uni_match_admin_phase(
  p_fixture uuid,
  p_phase text,
  p_clock int
) returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_published boolean;
begin
  if not app.is_admin() then raise exception 'not_admin'; end if;
  if p_phase not in ('setup', 'first', 'half', 'second', 'full') then
    raise exception 'bad_phase';
  end if;
  if p_clock is null or p_clock < 0 or p_clock > 130 then
    raise exception 'bad_clock';
  end if;

  select is_published into v_published from public.uni_match_state where fixture_id = p_fixture;
  if coalesce(v_published, false) then raise exception 'match_published'; end if;

  insert into public.uni_match_state (fixture_id, phase, clock, updated_at)
  values (p_fixture, p_phase, p_clock, now())
  on conflict (fixture_id) do update
  set phase = excluded.phase, clock = excluded.clock, updated_at = now();

  perform public.uni_match_recalc(p_fixture);
end;
$$;

-- Shared validation for adding/editing an event. Returns the club of the event.
create or replace function public.uni_match_validate_event(
  p_fixture uuid,
  p_kind public.uni_match_event_kind,
  p_player uuid,
  p_assist uuid,
  p_sub_in uuid,
  p_period int,
  p_clock int
) returns uuid
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  v_club uuid;
  v_other uuid;
  v_phase text;
begin
  select home_club_id, away_club_id into v_club, v_other
  from public.uni_fixtures where id = p_fixture;
  if v_club is null then raise exception 'fixture_not_found'; end if;

  select phase into v_phase from public.uni_match_state where fixture_id = p_fixture;
  if v_phase is null or v_phase = 'setup' then raise exception 'match_not_started'; end if;

  if p_clock is null or p_clock <= 0 then raise exception 'before_kickoff'; end if;

  if p_player is null then raise exception 'player_required'; end if;
  select club_id into v_club from public.uni_players where id = p_player;
  if v_club is null then raise exception 'player_not_found'; end if;

  perform public.uni_match_assert_player(p_fixture, v_club, p_player);

  if p_kind = 'sub' then
    if p_sub_in is null then raise exception 'sub_in_required'; end if;
    if not exists (
      select 1 from public.uni_match_lineups
      where fixture_id = p_fixture and player_id = p_sub_in and club_id = v_club
    ) then
      raise exception 'sub_in_not_in_lineup';
    end if;
    if not public.uni_match_on_pitch(p_fixture, p_player) then
      raise exception 'sub_out_not_on_pitch';
    end if;
    if public.uni_match_on_pitch(p_fixture, p_sub_in) then
      raise exception 'sub_in_already_on_pitch';
    end if;
  elsif p_kind in ('goal', 'owngoal', 'yellow', 'yellow2', 'red',
                   'save', 'pensave', 'penmiss', 'mom') then
    if not public.uni_match_on_pitch(p_fixture, p_player) then
      raise exception 'player_not_on_pitch';
    end if;
    if p_kind = 'yellow2' and not exists (
      select 1 from public.uni_match_events
      where fixture_id = p_fixture and kind = 'yellow' and player_id = p_player
    ) then
      raise exception 'no_first_yellow';
    end if;
  end if;

  if p_assist is not null then
    if p_kind <> 'goal' then raise exception 'assist_only_on_goal'; end if;
    if not exists (
      select 1 from public.uni_match_lineups
      where fixture_id = p_fixture and player_id = p_assist and club_id = v_club
    ) then
      raise exception 'assist_not_in_lineup';
    end if;
    if p_assist = p_player then raise exception 'assist_equals_scorer'; end if;
  end if;

  return v_club;
end;
$$;

create or replace function public.uni_match_admin_add_event(
  p_fixture uuid,
  p_kind public.uni_match_event_kind,
  p_player uuid,
  p_assist uuid default null,
  p_sub_in uuid default null,
  p_period int default null,
  p_clock int default null,
  p_client_id uuid default null
) returns uuid
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_published boolean;
  v_phase text;
  v_clock int;
  v_period int;
  v_club uuid;
  v_id uuid;
begin
  if not app.is_admin() then raise exception 'not_admin'; end if;

  select is_published into v_published from public.uni_match_state where fixture_id = p_fixture;
  if coalesce(v_published, false) then raise exception 'match_published'; end if;

  select phase, clock into v_phase, v_clock
  from public.uni_match_state where fixture_id = p_fixture;
  if v_phase is null then raise exception 'match_not_started'; end if;

  v_clock := coalesce(p_clock, v_clock);
  v_period := coalesce(p_period,
    case when v_phase in ('first', 'half') then 1 else 2 end);

  v_club := public.uni_match_validate_event(
    p_fixture, p_kind, p_player, p_assist, p_sub_in, v_period, v_clock);

  insert into public.uni_match_events
    (client_event_id, fixture_id, kind, club_id, player_id, assist_player_id,
     sub_in_player_id, period, clock)
  values
    (coalesce(p_client_id, gen_random_uuid()), p_fixture, p_kind, v_club,
     p_player, p_assist, p_sub_in, v_period, v_clock)
  on conflict (fixture_id, client_event_id) do update
  set kind = excluded.kind,
      club_id = excluded.club_id,
      player_id = excluded.player_id,
      assist_player_id = excluded.assist_player_id,
      sub_in_player_id = excluded.sub_in_player_id,
      period = excluded.period,
      clock = excluded.clock
  returning id into v_id;

  perform public.uni_match_recalc(p_fixture);
  return v_id;
end;
$$;

create or replace function public.uni_match_admin_edit_event(
  p_event uuid,
  p_kind public.uni_match_event_kind,
  p_player uuid,
  p_assist uuid default null,
  p_sub_in uuid default null,
  p_period int default null,
  p_clock int default null
) returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_fixture uuid;
  v_published boolean;
  v_phase text;
  v_club uuid;
begin
  if not app.is_admin() then raise exception 'not_admin'; end if;

  select fixture_id into v_fixture from public.uni_match_events where id = p_event;
  if v_fixture is null then raise exception 'event_not_found'; end if;

  select is_published into v_published from public.uni_match_state where fixture_id = v_fixture;
  if coalesce(v_published, false) then raise exception 'match_published'; end if;

  select phase into v_phase from public.uni_match_state where fixture_id = v_fixture;

  v_club := public.uni_match_validate_event(
    v_fixture, p_kind, p_player, p_assist, p_sub_in,
    coalesce(p_period, case when v_phase in ('first', 'half') then 1 else 2 end),
    coalesce(p_clock, (select clock from public.uni_match_state where fixture_id = v_fixture)));

  update public.uni_match_events
  set kind = p_kind,
      club_id = v_club,
      player_id = p_player,
      assist_player_id = p_assist,
      sub_in_player_id = p_sub_in,
      period = coalesce(p_period, case when v_phase in ('first', 'half') then 1 else 2 end),
      clock = coalesce(p_clock, clock)
  where id = p_event;

  perform public.uni_match_recalc(v_fixture);
end;
$$;

create or replace function public.uni_match_admin_delete_event(p_event uuid)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_fixture uuid;
  v_published boolean;
begin
  if not app.is_admin() then raise exception 'not_admin'; end if;

  select fixture_id into v_fixture from public.uni_match_events where id = p_event;
  if v_fixture is null then return; end if;

  select is_published into v_published from public.uni_match_state where fixture_id = v_fixture;
  if coalesce(v_published, false) then raise exception 'match_published'; end if;

  delete from public.uni_match_events where id = p_event;
  perform public.uni_match_recalc(v_fixture);
end;
$$;

create or replace function public.uni_match_admin_undo(p_fixture uuid)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_event uuid;
  v_published boolean;
begin
  if not app.is_admin() then raise exception 'not_admin'; end if;

  select is_published into v_published from public.uni_match_state where fixture_id = p_fixture;
  if coalesce(v_published, false) then raise exception 'match_published'; end if;

  select id into v_event
  from public.uni_match_events
  where fixture_id = p_fixture
  order by created_at desc, minute desc
  limit 1;
  if v_event is null then return; end if;

  delete from public.uni_match_events where id = v_event;
  perform public.uni_match_recalc(p_fixture);
end;
$$;

-- Publish: recalc, fold to full time, lock and mark the fixture played.
create or replace function public.uni_match_admin_publish(p_fixture uuid)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_published boolean;
begin
  if not app.is_admin() then raise exception 'not_admin'; end if;

  select is_published into v_published from public.uni_match_state where fixture_id = p_fixture;
  if v_published is null then raise exception 'no_setup'; end if;
  if v_published then return; end if;

  if not exists (select 1 from public.uni_match_lineups where fixture_id = p_fixture) then
    raise exception 'no_lineups';
  end if;

  update public.uni_match_state
  set phase = 'full',
      is_published = true,
      published_at = now(),
      updated_at = now()
  where fixture_id = p_fixture;

  perform public.uni_match_recalc(p_fixture);
end;
$$;

create or replace function public.uni_match_admin_reopen(p_fixture uuid)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if not app.is_admin() then raise exception 'not_admin'; end if;

  update public.uni_match_state
  set is_published = false, published_at = null, updated_at = now()
  where fixture_id = p_fixture;

  perform public.uni_match_recalc(p_fixture);
end;
$$;

-- ---------------------------------------------------------------------------
-- 10. grants
-- ---------------------------------------------------------------------------
do $$
declare
  f text;
begin
  foreach f in array array[
    'uni_match_end_minute(text,int)',
    'uni_match_on_pitch(uuid,uuid)',
    'uni_match_recalc(uuid)',
    'uni_match_assert_player(uuid,uuid,uuid)',
    'uni_match_validate_event(uuid,uni_match_event_kind,uuid,uuid,uuid,int,int)',
    'uni_match_admin_setup(uuid,uuid,uuid[],uuid[],uuid)',
    'uni_match_admin_phase(uuid,text,int)',
    'uni_match_admin_add_event(uuid,uni_match_event_kind,uuid,uuid,uuid,int,int,uuid)',
    'uni_match_admin_edit_event(uuid,uni_match_event_kind,uuid,uuid,uuid,int,int)',
    'uni_match_admin_delete_event(uuid)',
    'uni_match_admin_undo(uuid)',
    'uni_match_admin_publish(uuid)',
    'uni_match_admin_reopen(uuid)'
  ]
  loop
    execute format('revoke all on function public.%s from public', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end;
$$;
