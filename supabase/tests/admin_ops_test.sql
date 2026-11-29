-- pgTAP: admin operations (stat entry RPC + admin write policies).

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

-- fixtures ------------------------------------------------------------------
insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, aud, role) values
  ('f0000000-0000-0000-0000-000000000001', 'admin_ops@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"admin_ops","display_name":"Admin Ops","batch":"كادر"}',
   'authenticated', 'authenticated'),
  ('f0000000-0000-0000-0000-000000000002', 'manager_ops@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"manager_ops","display_name":"Manager Ops","batch":"29"}',
   'authenticated', 'authenticated');

update app.profiles set role = 'admin'
 where id = 'f0000000-0000-0000-0000-000000000001';

insert into app.real_teams (id, name, short_code) values
  ('f1000000-0000-0000-0000-000000000001', 'فريق إداري أ', 'ADM1'),
  ('f1000000-0000-0000-0000-000000000002', 'فريق إداري ب', 'ADM2');

insert into app.players (id, team_id, name, position, price) values
  ('f2000000-0000-0000-0000-000000000001', 'f1000000-0000-0000-0000-000000000001', 'لاعب أ', 'MID', 6.5),
  ('f2000000-0000-0000-0000-000000000002', 'f1000000-0000-0000-0000-000000000002', 'لاعب ب', 'FWD', 6.5);

insert into app.gameweeks (id, number, title, starts_at, deadline_at) values
  ('f3000000-0000-0000-0000-000000000001', 900, 'GW admin test',
   now() + interval '1 day', now() + interval '2 days');

insert into app.fixtures (id, gameweek_id, home_team_id, away_team_id, kickoff_at) values
  ('f4000000-0000-0000-0000-000000000001', 'f3000000-0000-0000-0000-000000000001',
   'f1000000-0000-0000-0000-000000000001', 'f1000000-0000-0000-0000-000000000002',
   now() + interval '1 day');

-- admin session -------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"f0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
set local role authenticated;

select has_function('public', 'admin_save_stats',
  array['uuid', 'jsonb'], 'public.admin_save_stats exists');

select lives_ok($$
  select public.admin_save_stats(
    'f4000000-0000-0000-0000-000000000001',
    '[{"player_id":"f2000000-0000-0000-0000-000000000001","played":true,"goals":2,"assists":1},
      {"player_id":"f2000000-0000-0000-0000-000000000002","played":true,"saves":4}]'::jsonb
  )
$$, 'admin can bulk-save stats');

select is((select goals from app.player_gameweek_stats
            where fixture_id = 'f4000000-0000-0000-0000-000000000001'
              and player_id = 'f2000000-0000-0000-0000-000000000001'),
  2, 'goals were upserted');

select is((select assists from app.player_gameweek_stats
            where fixture_id = 'f4000000-0000-0000-0000-000000000001'
              and player_id = 'f2000000-0000-0000-0000-000000000001'),
  1, 'assists were upserted');

-- a second save updates instead of duplicating
select lives_ok($$
  select public.admin_save_stats(
    'f4000000-0000-0000-0000-000000000001',
    '[{"player_id":"f2000000-0000-0000-0000-000000000001","played":true,"goals":3}]'::jsonb
  )
$$, 'admin can overwrite stats');
select is((select goals from app.player_gameweek_stats
            where fixture_id = 'f4000000-0000-0000-0000-000000000001'
              and player_id = 'f2000000-0000-0000-0000-000000000001'),
  3, 'overwrite replaced the previous value');
select is((select count(*) from app.player_gameweek_stats
            where fixture_id = 'f4000000-0000-0000-0000-000000000001'),
  2::bigint, 'no duplicate rows were created');

select lives_ok($$
  insert into app.real_teams (id, name, short_code)
  values ('f1000000-0000-0000-0000-000000000003', 'فريق إداري ج', 'ADM3')
$$, 'admin can insert a team');

select lives_ok($$
  update app.gameweeks set title = 'GW admin edited'
   where id = 'f3000000-0000-0000-0000-000000000001'
$$, 'admin can edit a gameweek');

-- manager session -----------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"f0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
set local role authenticated;

select throws_ok($$
  select public.admin_save_stats(
    'f4000000-0000-0000-0000-000000000001',
    '[{"player_id":"f2000000-0000-0000-0000-000000000001","goals":1}]'::jsonb
  )
$$, 'P0001', 'admin_only', 'manager cannot save stats');

select throws_ok($$
  insert into app.real_teams (id, name, short_code)
  values ('f1000000-0000-0000-0000-000000000004', 'فريق ممنوع', 'NO')
$$, '42501', null, 'manager cannot insert teams');

select is_empty($$
  update app.gameweeks set title = 'hacked'
   where id = 'f3000000-0000-0000-0000-000000000001'
  returning 1
$$, 'manager cannot edit gameweeks (RLS filters the row)');

select * from finish();
rollback;