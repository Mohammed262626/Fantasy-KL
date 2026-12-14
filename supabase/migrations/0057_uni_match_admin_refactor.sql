-- =========================================================
-- 0057 — Match admin: workflow stages, audit log, tighter validation
-- =========================================================
-- The match editor already had a clock phase (setup/first/half/second/full) and
-- a publish lock, but three things the admin requirements ask for were missing:
--
--   1. An explicit *workflow stage* — Scheduled > Lineups > Live > Review >
--      Published — so the section list reads like a task pipeline rather than a
--      raw clock. It is derived, never stored, so it cannot drift from the
--      clock/publish state that actually drives scoring.
--   2. An audit log: who did what, when, on which fixture, with the before/after
--      of the event. Written by triggers off the real tables (so no write path
--      can forget to log) plus one explicit call in the line-up RPC.
--   3. Tighter server validation: a substitute must come from the bench, and a
--      match can only be published with two complete XIs (11 + exactly one GK
--      each), so "publish with missing data" is impossible server-side.

-- ---------------------------------------------------------------------------
-- 1. Derived workflow stage
-- ---------------------------------------------------------------------------
create or replace function public.uni_match_stage(p_fixture uuid)
returns text
language sql
stable
security definer
set search_path = public, auth
as $$
  select case
    when coalesce(s.is_published, false)    then 'published'
    when s.phase = 'full'                   then 'review'
    when s.phase in ('first', 'half', 'second') then 'live'
    when exists (
      select 1 from public.uni_match_lineups l
      where l.fixture_id = p_fixture
    )                                       then 'lineups'
    else 'scheduled'
  end
  from (select 1) x
  left join public.uni_match_state s on s.fixture_id = p_fixture;
$$;

-- One row per fixture with everything the admin list needs to render the stage
-- without joining four tables by hand. Read-only; still governed by the RLS on
-- the underlying tables.
create or replace view public.uni_match_overview
with (security_invoker = true)
as
select
  f.id                as fixture_id,
  f.gameweek_id,
  f.kickoff_at,
  f.status,
  f.home_club_id,
  f.away_club_id,
  f.home_goals,
  f.away_goals,
  coalesce(s.phase, 'setup') as phase,
  coalesce(s.clock, 0)       as clock,
  coalesce(s.is_published, false) as is_published,
  public.uni_match_stage(f.id) as stage,
  (select count(*) from public.uni_match_lineups l
     where l.fixture_id = f.id and l.is_starter) as starters,
  (select count(distinct l.club_id) from public.uni_match_lineups l
     where l.fixture_id = f.id and l.is_starter) as clubs_ready,
  (select count(*) from public.uni_match_events e
     where e.fixture_id = f.id) as event_count
from public.uni_fixtures f
left join public.uni_match_state s on s.fixture_id = f.id;

grant select on public.uni_match_overview to authenticated;

-- ---------------------------------------------------------------------------
-- 2. Audit log
-- ---------------------------------------------------------------------------
-- Admin actions were only visible in the row they changed; there was no history.
-- `app.admin_audit` is append-only and admin-readable.
create table if not exists app.admin_audit (
  id          bigint generated always as identity primary key,
  created_at  timestamptz not null default now(),
  -- auth.uid() of the actor. Null for a superuser/psql write.
  actor       uuid,
  action      text not null,
  entity      text,
  entity_id   uuid,
  fixture_id  uuid,
  detail      jsonb
);

create index if not exists admin_audit_created_idx
  on app.admin_audit(created_at desc);
create index if not exists admin_audit_fixture_idx
  on app.admin_audit(fixture_id, created_at desc);

alter table app.admin_audit enable row level security;

drop policy if exists admin_audit_read on app.admin_audit;
create policy admin_audit_read on app.admin_audit
  for select to authenticated using (app.is_admin());

revoke all on app.admin_audit from anon, authenticated;
grant select on app.admin_audit to authenticated;
grant all on app.admin_audit to service_role;

-- PostgREST only exposes the `public` schema, so the admin UI reads the log
-- through this security-invoker view (RLS still applies as the caller).
create or replace view public.uni_admin_audit
with (security_invoker = true)
as select * from app.admin_audit;
grant select on public.uni_admin_audit to authenticated;

-- Single choke point so every writer records the same shape.
create or replace function app.audit(
  p_action   text,
  p_entity   text,
  p_entity_id uuid,
  p_fixture  uuid,
  p_detail   jsonb
) returns void
language plpgsql
security definer
set search_path = public, auth, app
as $$
begin
  insert into app.admin_audit(actor, action, entity, entity_id, fixture_id, detail)
  values (auth.uid(), p_action, p_entity, p_entity_id, p_fixture, p_detail);
end;
$$;

-- Trigger: any write to the timeline is logged, whatever path made it.
create or replace function app.audit_match_event()
returns trigger
language plpgsql
security definer
set search_path = public, auth, app
as $$
begin
  if tg_op = 'INSERT' then
    perform app.audit('match.event_add', 'match_event', new.id, new.fixture_id,
      jsonb_build_object('kind', new.kind, 'player', new.player_id,
        'assist', new.assist_player_id, 'sub_in', new.sub_in_player_id,
        'period', new.period, 'clock', new.clock, 'minute', new.minute));
    return new;
  elsif tg_op = 'UPDATE' then
    perform app.audit('match.event_edit', 'match_event', new.id, new.fixture_id,
      jsonb_build_object(
        'from', jsonb_build_object('kind', old.kind, 'player', old.player_id,
          'assist', old.assist_player_id, 'sub_in', old.sub_in_player_id,
          'period', old.period, 'clock', old.clock),
        'to',   jsonb_build_object('kind', new.kind, 'player', new.player_id,
          'assist', new.assist_player_id, 'sub_in', new.sub_in_player_id,
          'period', new.period, 'clock', new.clock)));
    return new;
  else
    perform app.audit('match.event_delete', 'match_event', old.id, old.fixture_id,
      jsonb_build_object('kind', old.kind, 'player', old.player_id,
        'minute', old.minute));
    return old;
  end if;
end;
$$;

drop trigger if exists audit_match_event on public.uni_match_events;
create trigger audit_match_event
  after insert or update or delete on public.uni_match_events
  for each row execute function app.audit_match_event();

-- Trigger: phase / publish / reopen transitions.
create or replace function app.audit_match_state()
returns trigger
language plpgsql
security definer
set search_path = public, auth, app
as $$
declare
  v_action text;
begin
  if new.is_published and not coalesce(old.is_published, false) then
    v_action := 'match.publish';
  elsif coalesce(old.is_published, false) and not new.is_published then
    v_action := 'match.reopen';
  else
    v_action := 'match.phase';
  end if;

  perform app.audit(v_action, 'match', new.fixture_id, new.fixture_id,
    jsonb_build_object(
      'phase', new.phase, 'clock', new.clock,
      'prev_phase', old.phase, 'prev_clock', old.clock,
      'published', new.is_published));

  return new;
end;
$$;

drop trigger if exists audit_match_state on public.uni_match_state;
create trigger audit_match_state
  after update on public.uni_match_state
  for each row execute function app.audit_match_state();

-- ---------------------------------------------------------------------------
-- 3. Tighter validation
-- ---------------------------------------------------------------------------

-- A substitute must be a bench player. Previously a starter who had already
-- been subbed off was "not on the pitch" and could be sent back on.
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
    -- must be on this club's bench
    if not exists (
      select 1 from public.uni_match_lineups
      where fixture_id = p_fixture and player_id = p_sub_in
        and club_id = v_club and not is_starter
    ) then
      raise exception 'sub_in_not_on_bench';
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

-- Publish requires two complete XIs: 11 starters and exactly one goalkeeper per
-- club. This supersedes 0054 (which only required *a* starter from each club).
create or replace function public.uni_match_admin_publish(p_fixture uuid)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_published boolean;
  v_home uuid;
  v_away uuid;
begin
  if not app.is_admin() then raise exception 'not_admin'; end if;

  select is_published into v_published from public.uni_match_state where fixture_id = p_fixture;
  if v_published is null then raise exception 'no_setup'; end if;
  if v_published then return; end if;

  select home_club_id, away_club_id into v_home, v_away
  from public.uni_fixtures where id = p_fixture;

  -- both clubs must be present, each with 11 starters and exactly one GK
  if (select count(distinct club_id)
      from public.uni_match_lineups
      where fixture_id = p_fixture and is_starter) < 2 then
    raise exception 'no_lineups';
  end if;

  if exists (
    select 1
    from (values (v_home), (v_away)) c(club_id)
    where (
      select count(*) from public.uni_match_lineups l
      where l.fixture_id = p_fixture and l.club_id = c.club_id and l.is_starter
    ) <> 11
    or (
      select count(*) from public.uni_match_lineups l
      join public.uni_players p on p.id = l.player_id
      where l.fixture_id = p_fixture and l.club_id = c.club_id
        and l.is_starter and p.position = 'GK'
    ) <> 1
  ) then
    raise exception 'incomplete_lineups';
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

-- ---------------------------------------------------------------------------
-- 4. Line-up save: audit + keep the existing rules (11, one GK, no duplicates)
-- ---------------------------------------------------------------------------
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

  v_slot := 0;
  foreach v_id in array p_starters loop
    v_slot := v_slot + 1;
    insert into public.uni_match_lineups
      (fixture_id, club_id, player_id, is_starter, slot, bench_order, is_captain)
    values (p_fixture, p_club, v_id, true, v_slot, null,
            p_captain is not null and p_captain = v_id);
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

  insert into public.uni_match_state (fixture_id) values (p_fixture)
  on conflict (fixture_id) do nothing;

  perform public.uni_match_recalc(p_fixture);

  perform app.audit('match.lineups_set', 'match_lineups', null, p_fixture,
    jsonb_build_object('club', p_club,
      'starters', coalesce(array_length(p_starters, 1), 0),
      'bench', coalesce(array_length(p_bench, 1), 0),
      'captain', p_captain));
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Reports section — storage + admin access (the More page form and the
--    server-side Telegram relay land in a later migration; this is the section
--    target so "Reports" is a real place, not a placeholder).
-- ---------------------------------------------------------------------------
create table if not exists public.uni_reports (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid,
  email       text,
  subject     text,
  message     text not null,
  app_version text,
  platform    text,
  status      text not null default 'open' check (status in ('open', 'resolved')),
  admin_note  text,
  created_at  timestamptz not null default now(),
  resolved_at timestamptz
);

create index if not exists uni_reports_created_idx
  on public.uni_reports(created_at desc);

alter table public.uni_reports enable row level security;

-- a signed-in user files a report as themselves; only admins read them back
drop policy if exists uni_reports_insert on public.uni_reports;
create policy uni_reports_insert on public.uni_reports
  for insert to authenticated
  with check (user_id = auth.uid() or user_id is null);

drop policy if exists uni_reports_read on public.uni_reports;
create policy uni_reports_read on public.uni_reports
  for select to authenticated using (app.is_admin());

drop policy if exists uni_reports_admin on public.uni_reports;
create policy uni_reports_admin on public.uni_reports
  for update to authenticated
  using (app.is_admin()) with check (app.is_admin());

drop policy if exists uni_reports_delete on public.uni_reports;
create policy uni_reports_delete on public.uni_reports
  for delete to authenticated using (app.is_admin());

grant select, insert, update, delete on public.uni_reports to authenticated;

-- ---------------------------------------------------------------------------
-- 6. grants
-- ---------------------------------------------------------------------------
do $$
declare
  f text;
begin
  foreach f in array array[
    'uni_match_stage(uuid)',
    'uni_match_validate_event(uuid,uni_match_event_kind,uuid,uuid,uuid,int,int)',
    'uni_match_admin_publish(uuid)',
    'uni_match_admin_setup(uuid,uuid,uuid[],uuid[],uuid)'
  ]
  loop
    execute format('revoke all on function public.%s from public', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end;
$$;
