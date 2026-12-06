-- pgTAP: leagues, standings, feed and the admin flag.

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

-- ---------------------------------------------------------------------------
-- fixture
-- ---------------------------------------------------------------------------
delete from public.uni_league_members
 where squad_id in (select id from public.uni_squads
                    where user_id = 'e4000000-0000-0000-0000-000000000001');
delete from public.uni_leagues where code in ('SOCIAL1', 'SOCIAL2');
delete from public.uni_squads where user_id = 'e4000000-0000-0000-0000-000000000001';
delete from public.uni_player_stats
 where player_id = 'c3000000-0000-0000-0000-000000000001';
delete from public.uni_gameweeks where number = 998;
delete from auth.users where id = 'e4000000-0000-0000-0000-000000000001';
delete from public.uni_players where id::text like 'c3000000-%';
delete from public.uni_clubs where id::text like 'd3000000-%';

insert into public.uni_clubs (id, name, short_name) values
  ('d3000000-0000-0000-0000-000000000001', 'Social Club', 'SC');
insert into public.uni_players (id, club_id, name, position, price) values
  ('c3000000-0000-0000-0000-000000000001',
   'd3000000-0000-0000-0000-000000000001', 'Social Star', 'MID', 5.0);

insert into public.uni_gameweeks (id, number, deadline, is_finished, is_current) values
  ('f3000000-0000-0000-0000-000000000998', 998, now() - interval '2 days', true, false);

insert into public.uni_player_stats
  (gameweek_id, player_id, minutes, goals, assists, points)
values
  ('f3000000-0000-0000-0000-000000000998',
   'c3000000-0000-0000-0000-000000000001', 90, 0, 0, 5);

insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, aud, role)
values ('e4000000-0000-0000-0000-000000000001', 'uni_social@kamsa.test',
  '{"provider":"email","providers":["email"]}', '{"team_name":"Social FC"}',
  'authenticated', 'authenticated');

insert into public.uni_squads (id, user_id, name, bank, free_transfers) values
  ('a3000000-0000-0000-0000-000000000001',
   'e4000000-0000-0000-0000-000000000001', 'Social FC', 95.0, 1);
insert into public.uni_squad_players
  (squad_id, player_id, is_starter, is_captain, is_vice, purchase_price)
values
  ('a3000000-0000-0000-0000-000000000001',
   'c3000000-0000-0000-0000-000000000001', true, true, false, 5.0);

select set_config('request.jwt.claims',
  '{"sub":"e4000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
set local role authenticated;

-- ---------------------------------------------------------------------------
-- feed
-- ---------------------------------------------------------------------------
select has_table('public', 'uni_posts', 'uni_posts exists');
select ok((select count(*) from public.uni_posts) >= 1, 'welcome post seeded');
select throws_ok($$
  insert into public.uni_posts (body) values ('self-promoted')
$$, '42501', null, 'non-admin cannot post to the feed');

-- ---------------------------------------------------------------------------
-- league creation + join
-- ---------------------------------------------------------------------------
select has_function('public', 'uni_create_league',
  array['text', 'text', 'boolean'], 'uni_create_league exists');
select has_function('public', 'uni_join_league',
  array['text'], 'uni_join_league exists');
select has_function('public', 'uni_league_standings',
  array['uuid'], 'uni_league_standings exists');

select lives_ok($$
  select public.uni_create_league('Social League', 'social1', true)
$$, 'league created (code normalised to upper case)');

select is(
  (select code from public.uni_leagues where name = 'Social League'),
  'SOCIAL1', 'league code stored upper case');
select is(
  (select count(*) from public.uni_league_members
   where squad_id = 'a3000000-0000-0000-0000-000000000001'),
  1::bigint, 'creator joined automatically');

select throws_ok($$
  select public.uni_create_league('Another', 'SOCIAL1', true)
$$, 'P0001', 'league_code_taken', 'duplicate code rejected');

select throws_ok($$
  select public.uni_join_league('NOPE-404')
$$, 'P0001', 'league_not_found', 'unknown code rejected');

-- ---------------------------------------------------------------------------
-- standings
-- ---------------------------------------------------------------------------
select is(
  (select count(*) from public.uni_league_standings(
    (select id from public.uni_leagues where code = 'SOCIAL1'))),
  1::bigint, 'one team in the league');

select is(
  (select total_points from public.uni_league_standings(
    (select id from public.uni_leagues where code = 'SOCIAL1'))),
  0, 'standings read stored results (none calculated yet)');

-- scoring is the admin's job; seed the stored result it would produce
reset role;
insert into public.uni_squad_results
  (gameweek_id, squad_id, base_points, points_hit, total_points, auto_subs)
values
  ('f3000000-0000-0000-0000-000000000998',
   'a3000000-0000-0000-0000-000000000001', 10, 0, 10, 0);
set local role authenticated;

select is(
  (select total_points from public.uni_league_standings(
    (select id from public.uni_leagues where code = 'SOCIAL1'))),
  10, 'standings include the stored GW result');

select is(
  (select rank from public.uni_league_standings(
    (select id from public.uni_leagues where code = 'SOCIAL1'))),
  1, 'single team ranked first');

-- second league + join by code (seed as postgres: no owner)
reset role;
insert into public.uni_leagues (name, code, is_private, owner_id)
values ('Second League', 'SOCIAL2', false, null);
set local role authenticated;

select lives_ok($$
  select public.uni_join_league('social2')
$$, 'join by code accepted');

select is(
  (select count(*) from public.uni_league_members
   where squad_id = 'a3000000-0000-0000-0000-000000000001'),
  2::bigint, 'membership added for the second league');

-- calling join again is idempotent
select lives_ok($$
  select public.uni_join_league('SOCIAL2')
$$, 'joining twice is a no-op');
select is(
  (select count(*) from public.uni_league_members
   where squad_id = 'a3000000-0000-0000-0000-000000000001'),
  2::bigint, 'still two memberships');

-- ---------------------------------------------------------------------------
-- admin flag
-- ---------------------------------------------------------------------------
select is(public.uni_is_admin(), false, 'manager is not an admin');

select * from finish();
rollback;