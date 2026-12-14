-- pgTAP: university match admin — workflow stages, validation, audit, perms.
-- Covers 0057.

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

-- ---- fixtures --------------------------------------------------------------
insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, aud, role) values
  ('e0000000-0000-0000-0000-000000000001', 'uni_admin@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"uni_admin","display_name":"Uni Admin","batch":"كادر"}',
   'authenticated', 'authenticated'),
  ('e0000000-0000-0000-0000-000000000002', 'uni_manager@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"uni_manager","display_name":"Uni Manager","batch":"29"}',
   'authenticated', 'authenticated');

update app.profiles set role = 'admin'
 where id = 'e0000000-0000-0000-0000-000000000001';

insert into public.uni_clubs (id, name, short_name) values
  ('c0000000-0000-0000-0000-00000000000a'::uuid, 'Batch A', 'A'),
  ('c0000000-0000-0000-0000-00000000000b'::uuid, 'Batch B', 'B');

-- 14 players a side: *01 is the keeper, the rest outfield.
insert into public.uni_players (club_id, name, position, price)
select 'c0000000-0000-0000-0000-00000000000a'::uuid,
       'A' || lpad(g::text, 2, '0'),
       case when g = 1 then 'GK' else 'MID' end,
       5.0
from generate_series(1, 14) g
union all
select 'c0000000-0000-0000-0000-00000000000b'::uuid,
       'B' || lpad(g::text, 2, '0'),
       case when g = 1 then 'GK' else 'MID' end,
       5.0
from generate_series(1, 14) g;

insert into public.uni_gameweeks (id, number, deadline) values
  ('90000000-0000-0000-0000-000000000901', 901, now() + interval '1 day');

insert into public.uni_fixtures (id, gameweek_id, home_club_id, away_club_id, kickoff_at)
values ('f0000000-0000-0000-0000-000000000001',
        '90000000-0000-0000-0000-000000000901',
        'c0000000-0000-0000-0000-00000000000a',
        'c0000000-0000-0000-0000-00000000000b',
        now() + interval '2 hours');

-- ---- admin session ---------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"e0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
set local role authenticated;

select has_function('public', 'uni_match_stage', array['uuid'],
  'public.uni_match_stage exists');
select is(public.uni_match_stage('f0000000-0000-0000-0000-000000000001'),
  'scheduled', 'a fresh fixture is scheduled');

select lives_ok($$
  select public.uni_match_admin_setup(
    'f0000000-0000-0000-0000-000000000001',
    'c0000000-0000-0000-0000-00000000000a',
    (select array_agg(id order by name) from public.uni_players
       where club_id = 'c0000000-0000-0000-0000-00000000000a'
         and name between 'A01' and 'A11'),
    (select array_agg(id order by name) from public.uni_players
       where club_id = 'c0000000-0000-0000-0000-00000000000a'
         and name between 'A12' and 'A14'),
    null)
$$, 'admin saves the home XI (11 + one keeper)');
select is(public.uni_match_stage('f0000000-0000-0000-0000-000000000001'),
  'lineups', 'stage is lineups after one XI');

select throws_ok($$
  select public.uni_match_admin_publish('f0000000-0000-0000-0000-000000000001')
$$, 'no_lineups', 'publish is rejected with only one XI');

select lives_ok($$
  select public.uni_match_admin_setup(
    'f0000000-0000-0000-0000-000000000001',
    'c0000000-0000-0000-0000-00000000000b',
    (select array_agg(id order by name) from public.uni_players
       where club_id = 'c0000000-0000-0000-0000-00000000000b'
         and name between 'B01' and 'B11'),
    (select array_agg(id order by name) from public.uni_players
       where club_id = 'c0000000-0000-0000-0000-00000000000b'
         and name between 'B12' and 'B14'),
    null)
$$, 'admin saves the away XI');

select lives_ok($$
  select public.uni_match_admin_phase(
    'f0000000-0000-0000-0000-000000000001', 'first', 10)
$$, 'kick off');
select is(public.uni_match_stage('f0000000-0000-0000-0000-000000000001'),
  'live', 'stage is live once the clock runs');

-- a bench player comes on for a starter -> allowed
select lives_ok($$
  select public.uni_match_admin_add_event(
    'f0000000-0000-0000-0000-000000000001', 'sub',
    (select id from public.uni_players where club_id = 'c0000000-0000-0000-0000-00000000000a' and name = 'A02'),
    null,
    (select id from public.uni_players where club_id = 'c0000000-0000-0000-0000-00000000000a' and name = 'A12'),
    1, 20, null)
$$, 'a substitute may come from the bench');

-- sending a previously-subbed-off starter back on -> rejected
select throws_ok($$
  select public.uni_match_admin_add_event(
    'f0000000-0000-0000-0000-000000000001', 'sub',
    (select id from public.uni_players where club_id = 'c0000000-0000-0000-0000-00000000000a' and name = 'A03'),
    null,
    (select id from public.uni_players where club_id = 'c0000000-0000-0000-0000-00000000000a' and name = 'A02'),
    1, 30, null)
$$, 'sub_in_not_on_bench', 'a starter cannot come back on as a sub');

select ok((select count(*) from public.uni_admin_audit
            where fixture_id = 'f0000000-0000-0000-0000-000000000001') > 0,
  'the timeline and line-ups were written to the audit log');

-- finish + publish with two complete XIs
select lives_ok($$
  select public.uni_match_admin_phase(
    'f0000000-0000-0000-0000-000000000001', 'full', 90)
$$, 'end the match');
select lives_ok($$
  select public.uni_match_admin_publish('f0000000-0000-0000-0000-000000000001')
$$, 'publish succeeds with two complete XIs');
select is(public.uni_match_stage('f0000000-0000-0000-0000-000000000001'),
  'published', 'stage is published');

-- ---- non-admin session -----------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"e0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);

select throws_ok($$
  select public.uni_match_admin_setup(
    'f0000000-0000-0000-0000-000000000001',
    'c0000000-0000-0000-0000-00000000000a',
    (select array_agg(id order by name) from public.uni_players
       where club_id = 'c0000000-0000-0000-0000-00000000000a'
         and name between 'A01' and 'A11'),
    null, null)
$$, 'not_admin', 'a non-admin cannot save a line-up');

select throws_ok($$
  select public.uni_match_admin_publish('f0000000-0000-0000-0000-000000000001')
$$, 'not_admin', 'a non-admin cannot publish');

select is((select count(*)::int from public.uni_admin_audit
            where fixture_id = 'f0000000-0000-0000-0000-000000000001'),
  0, 'a non-admin cannot read the audit log');

select * from finish();
rollback;
