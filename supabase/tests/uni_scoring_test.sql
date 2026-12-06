-- pgTAP: admin GW calculation — scoring, captain, auto-subs, hits, next GW.
-- IDs use c4/d4/e5/a4/f4 prefixes to stay isolated from other suites.

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

-- ---------------------------------------------------------------------------
-- fixture
-- ---------------------------------------------------------------------------
delete from public.uni_squad_results
 where squad_id = 'a4000000-0000-0000-0000-000000000001';
delete from public.uni_transfers
 where squad_id = 'a4000000-0000-0000-0000-000000000001';
delete from public.uni_squad_players
 where squad_id = 'a4000000-0000-0000-0000-000000000001';
delete from public.uni_squads where id = 'a4000000-0000-0000-0000-000000000001';
delete from public.uni_player_stats
 where player_id::text like 'c4000000-%';
delete from public.uni_gameweeks where number in (997, 998);
delete from auth.users where id = 'e5000000-0000-0000-0000-000000000001';
delete from public.uni_players where id::text like 'c4000000-%';
delete from public.uni_clubs where id::text like 'd4000000-%';

insert into public.uni_clubs (id, name, short_name) values
  ('d4000000-0000-0000-0000-000000000001', 'S1', 'S1'),
  ('d4000000-0000-0000-0000-000000000002', 'S2', 'S2'),
  ('d4000000-0000-0000-0000-000000000003', 'S3', 'S3'),
  ('d4000000-0000-0000-0000-000000000004', 'S4', 'S4'),
  ('d4000000-0000-0000-0000-000000000005', 'S5', 'S5'),
  ('d4000000-0000-0000-0000-000000000006', 'S6', 'S6');

insert into public.uni_players (id, club_id, name, position, price) values
  ('c4000000-0000-0000-0000-000000000001', 'd4000000-0000-0000-0000-000000000001', 'GK1', 'GK', 4.0),
  ('c4000000-0000-0000-0000-000000000002', 'd4000000-0000-0000-0000-000000000001', 'DEF1', 'DEF', 4.0),
  ('c4000000-0000-0000-0000-000000000003', 'd4000000-0000-0000-0000-000000000002', 'DEF2', 'DEF', 4.0),
  ('c4000000-0000-0000-0000-000000000004', 'd4000000-0000-0000-0000-000000000003', 'DEF3', 'DEF', 4.0),
  ('c4000000-0000-0000-0000-000000000005', 'd4000000-0000-0000-0000-000000000004', 'DEF4', 'DEF', 4.0),
  ('c4000000-0000-0000-0000-000000000006', 'd4000000-0000-0000-0000-000000000002', 'MID1', 'MID', 4.0),
  ('c4000000-0000-0000-0000-000000000007', 'd4000000-0000-0000-0000-000000000003', 'MID2', 'MID', 4.0),
  ('c4000000-0000-0000-0000-000000000008', 'd4000000-0000-0000-0000-000000000004', 'MID3', 'MID', 4.0),
  ('c4000000-0000-0000-0000-000000000009', 'd4000000-0000-0000-0000-000000000005', 'MID4', 'MID', 4.0),
  ('c4000000-0000-0000-0000-000000000010', 'd4000000-0000-0000-0000-000000000005', 'FWD1', 'FWD', 4.0),
  ('c4000000-0000-0000-0000-000000000011', 'd4000000-0000-0000-0000-000000000006', 'FWD2', 'FWD', 4.0),
  -- bench, in order
  ('c4000000-0000-0000-0000-000000000012', 'd4000000-0000-0000-0000-000000000006', 'GK2', 'GK', 4.0),
  ('c4000000-0000-0000-0000-000000000013', 'd4000000-0000-0000-0000-000000000001', 'DEF5', 'DEF', 4.0),
  ('c4000000-0000-0000-0000-000000000014', 'd4000000-0000-0000-0000-000000000003', 'MID5', 'MID', 4.0),
  ('c4000000-0000-0000-0000-000000000015', 'd4000000-0000-0000-0000-000000000004', 'FWD3', 'FWD', 4.0);

insert into public.uni_gameweeks (id, number, deadline, is_current) values
  ('f4000000-0000-0000-0000-000000000997', 997, now() - interval '1 day', true),
  ('f4000000-0000-0000-0000-000000000998', 998, now() + interval '6 days', false);

insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, aud, role)
values ('e5000000-0000-0000-0000-000000000001', 'uni_admin@kamsa.test',
  '{"provider":"email","providers":["email"]}',
  '{"username":"uni_admin","display_name":"Uni Admin"}',
  'authenticated', 'authenticated');

insert into public.uni_squads (id, user_id, name, bank, free_transfers) values
  ('a4000000-0000-0000-0000-000000000001',
   'e5000000-0000-0000-0000-000000000001', 'Admin FC', 100.0, 1);

insert into public.uni_squad_players
  (squad_id, player_id, is_starter, is_captain, is_vice, sub_order, purchase_price)
values
  ('a4000000-0000-0000-0000-000000000001', 'c4000000-0000-0000-0000-000000000001', true, false, false, null, 4.0),
  ('a4000000-0000-0000-0000-000000000001', 'c4000000-0000-0000-0000-000000000002', true, false, false, null, 4.0),
  ('a4000000-0000-0000-0000-000000000001', 'c4000000-0000-0000-0000-000000000003', true, false, false, null, 4.0),
  ('a4000000-0000-0000-0000-000000000001', 'c4000000-0000-0000-0000-000000000004', true, false, false, null, 4.0),
  ('a4000000-0000-0000-0000-000000000001', 'c4000000-0000-0000-0000-000000000005', true, false, false, null, 4.0),
  ('a4000000-0000-0000-0000-000000000001', 'c4000000-0000-0000-0000-000000000006', true, false, false, null, 4.0),
  ('a4000000-0000-0000-0000-000000000001', 'c4000000-0000-0000-0000-000000000007', true, false, false, null, 4.0),
  ('a4000000-0000-0000-0000-000000000001', 'c4000000-0000-0000-0000-000000000008', true, false, false, null, 4.0),
  ('a4000000-0000-0000-0000-000000000001', 'c4000000-0000-0000-0000-000000000009', true, false, false, null, 4.0),
  ('a4000000-0000-0000-0000-000000000001', 'c4000000-0000-0000-0000-000000000010', true, true, false, null, 4.0),
  ('a4000000-0000-0000-0000-000000000001', 'c4000000-0000-0000-0000-000000000011', true, false, true, null, 4.0),
  ('a4000000-0000-0000-0000-000000000001', 'c4000000-0000-0000-0000-000000000012', false, false, false, 1, 4.0),
  ('a4000000-0000-0000-0000-000000000001', 'c4000000-0000-0000-0000-000000000013', false, false, false, 2, 4.0),
  ('a4000000-0000-0000-0000-000000000001', 'c4000000-0000-0000-0000-000000000014', false, false, false, 3, 4.0),
  ('a4000000-0000-0000-0000-000000000001', 'c4000000-0000-0000-0000-000000000015', false, false, false, 4, 4.0);

-- stats: GK1 and MID2 play 0; bench GK2 and MID5 come on
insert into public.uni_player_stats
  (gameweek_id, player_id, minutes, goals, assists, clean_sheet, yellow_cards, red_cards, points)
values
  ('f4000000-0000-0000-0000-000000000997', 'c4000000-0000-0000-0000-000000000001', 0, 0, 0, false, 0, 0, 0),
  ('f4000000-0000-0000-0000-000000000997', 'c4000000-0000-0000-0000-000000000002', 90, 1, 0, true, 1, 0, 0),
  ('f4000000-0000-0000-0000-000000000997', 'c4000000-0000-0000-0000-000000000003', 90, 0, 0, false, 0, 0, 0),
  ('f4000000-0000-0000-0000-000000000997', 'c4000000-0000-0000-0000-000000000004', 90, 0, 0, false, 0, 0, 0),
  ('f4000000-0000-0000-0000-000000000997', 'c4000000-0000-0000-0000-000000000005', 90, 0, 0, false, 0, 0, 0),
  ('f4000000-0000-0000-0000-000000000997', 'c4000000-0000-0000-0000-000000000006', 90, 0, 1, false, 0, 0, 0),
  ('f4000000-0000-0000-0000-000000000997', 'c4000000-0000-0000-0000-000000000007', 0, 0, 0, false, 0, 0, 0),
  ('f4000000-0000-0000-0000-000000000997', 'c4000000-0000-0000-0000-000000000008', 90, 0, 0, false, 0, 0, 0),
  ('f4000000-0000-0000-0000-000000000997', 'c4000000-0000-0000-0000-000000000009', 90, 0, 0, false, 0, 0, 0),
  ('f4000000-0000-0000-0000-000000000997', 'c4000000-0000-0000-0000-000000000010', 90, 2, 0, false, 0, 0, 0),
  ('f4000000-0000-0000-0000-000000000997', 'c4000000-0000-0000-0000-000000000011', 90, 0, 0, false, 0, 0, 0),
  ('f4000000-0000-0000-0000-000000000997', 'c4000000-0000-0000-0000-000000000012', 90, 0, 0, false, 0, 0, 0),
  ('f4000000-0000-0000-0000-000000000997', 'c4000000-0000-0000-0000-000000000014', 90, 1, 0, false, 0, 0, 0),
  ('f4000000-0000-0000-0000-000000000997', 'c4000000-0000-0000-0000-000000000013', 0, 0, 0, false, 0, 0, 0),
  ('f4000000-0000-0000-0000-000000000997', 'c4000000-0000-0000-0000-000000000015', 0, 0, 0, false, 0, 0, 0);

insert into public.uni_transfers
  (squad_id, gameweek_id, player_out_id, player_in_id, price_out, price_in, points_hit)
values
  ('a4000000-0000-0000-0000-000000000001',
   'f4000000-0000-0000-0000-000000000997',
   'c4000000-0000-0000-0000-000000000015',
   'c4000000-0000-0000-0000-000000000013',
   4.0, 4.0, 4);

-- ---------------------------------------------------------------------------
-- manager cannot calculate
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"e5000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
set local role authenticated;

select throws_ok($$
  select public.uni_calculate_gameweek('f4000000-0000-0000-0000-000000000997')
$$, 'P0001', 'not_admin', 'managers cannot calculate points');

-- ---------------------------------------------------------------------------
-- promote to admin and calculate
-- ---------------------------------------------------------------------------
reset role;
insert into app.profiles (id, username, display_name, batch, role)
values ('e5000000-0000-0000-0000-000000000001', 'uni_admin', 'Uni Admin', 'N/A', 'admin')
on conflict (id) do update set role = 'admin';
set local role authenticated;

select lives_ok($$
  select public.uni_calculate_gameweek('f4000000-0000-0000-0000-000000000997')
$$, 'admin can calculate the gameweek');

select is(
  (select points from public.uni_player_stats
   where gameweek_id = 'f4000000-0000-0000-0000-000000000997'
     and player_id = 'c4000000-0000-0000-0000-000000000002'),
  11, 'DEF goal + clean sheet + 60min - yellow = 11');

select is(
  (select points from public.uni_player_stats
   where gameweek_id = 'f4000000-0000-0000-0000-000000000997'
     and player_id = 'c4000000-0000-0000-0000-000000000010'),
  10, 'captain stats remain 10 before the multiplier');

select is(
  (select auto_subs from public.uni_squad_results
   where gameweek_id = 'f4000000-0000-0000-0000-000000000997'
     and squad_id = 'a4000000-0000-0000-0000-000000000001'),
  2, 'GK and MID auto-subs applied');

select is(
  (select base_points from public.uni_squad_results
   where gameweek_id = 'f4000000-0000-0000-0000-000000000997'
     and squad_id = 'a4000000-0000-0000-0000-000000000001'),
  57, 'base points include auto-subs and captain x2');

select is(
  (select points_hit from public.uni_squad_results
   where gameweek_id = 'f4000000-0000-0000-0000-000000000997'
     and squad_id = 'a4000000-0000-0000-0000-000000000001'),
  4, 'transfer hit stored');

select is(
  (select total_points from public.uni_squad_results
   where gameweek_id = 'f4000000-0000-0000-0000-000000000997'
     and squad_id = 'a4000000-0000-0000-0000-000000000001'),
  53, 'total = base - hits');

select is(
  (select is_finished from public.uni_gameweeks
   where id = 'f4000000-0000-0000-0000-000000000997'),
  true, 'gameweek marked finished');

select is(
  (select is_current from public.uni_gameweeks
   where id = 'f4000000-0000-0000-0000-000000000998'),
  true, 'next gameweek opened');

select is(
  (select free_transfers from public.uni_squads
   where id = 'a4000000-0000-0000-0000-000000000001'),
  2, 'weekly free transfer granted');

select lives_ok($$
  select public.uni_calculate_gameweek('f4000000-0000-0000-0000-000000000997')
$$, 'recalculation is safe to run again');

select is((
  select count(*) from public.uni_squad_results
  where gameweek_id = 'f4000000-0000-0000-0000-000000000997'
    and squad_id = 'a4000000-0000-0000-0000-000000000001'),
  1::bigint, 'recalculation upserts the same single result row');
select is((
  select total_points from public.uni_squad_results
  where gameweek_id = 'f4000000-0000-0000-0000-000000000997'
    and squad_id = 'a4000000-0000-0000-0000-000000000001'),
  53, 'recalculation keeps the same total');
select is((
  select free_transfers from public.uni_squads
  where id = 'a4000000-0000-0000-0000-000000000001'),
  2, 'recalculation does not grant a second free transfer');

select * from finish();
rollback;