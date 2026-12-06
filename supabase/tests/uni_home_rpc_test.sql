-- pgTAP: Home tab actions — lineup, captain, transfers, deadline lock.

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

-- ---------------------------------------------------------------------------
-- fixture (rolled back)
-- ---------------------------------------------------------------------------
delete from public.uni_transfers
 where squad_id in (select id from public.uni_squads
                    where user_id = 'e3000000-0000-0000-0000-000000000001');
delete from public.uni_squad_players
 where squad_id in (select id from public.uni_squads
                    where user_id = 'e3000000-0000-0000-0000-000000000001');
delete from public.uni_squads
 where user_id = 'e3000000-0000-0000-0000-000000000001';
delete from public.uni_gameweeks where number = 999;
delete from auth.users where id = 'e3000000-0000-0000-0000-000000000001';
delete from public.uni_players where id::text like 'c2000000-%';
delete from public.uni_clubs where id::text like 'd2000000-%';

insert into public.uni_clubs (id, name, short_name) values
  ('d2000000-0000-0000-0000-000000000001', 'H1', 'H1'),
  ('d2000000-0000-0000-0000-000000000002', 'H2', 'H2'),
  ('d2000000-0000-0000-0000-000000000003', 'H3', 'H3'),
  ('d2000000-0000-0000-0000-000000000004', 'H4', 'H4'),
  ('d2000000-0000-0000-0000-000000000005', 'H5', 'H5'),
  ('d2000000-0000-0000-0000-000000000006', 'H6', 'H6');

insert into public.uni_players (id, club_id, name, position, price) values
  ('c2000000-0000-0000-0000-000000000001', 'd2000000-0000-0000-0000-000000000001', 'GK1', 'GK', 4.0),
  ('c2000000-0000-0000-0000-000000000002', 'd2000000-0000-0000-0000-000000000002', 'GK2', 'GK', 4.5),
  ('c2000000-0000-0000-0000-000000000003', 'd2000000-0000-0000-0000-000000000001', 'D1', 'DEF', 4.0),
  ('c2000000-0000-0000-0000-000000000004', 'd2000000-0000-0000-0000-000000000001', 'D2', 'DEF', 4.0),
  ('c2000000-0000-0000-0000-000000000005', 'd2000000-0000-0000-0000-000000000002', 'D3', 'DEF', 4.5),
  ('c2000000-0000-0000-0000-000000000006', 'd2000000-0000-0000-0000-000000000003', 'D4', 'DEF', 5.0),
  ('c2000000-0000-0000-0000-000000000007', 'd2000000-0000-0000-0000-000000000003', 'D5', 'DEF', 5.0),
  ('c2000000-0000-0000-0000-000000000008', 'd2000000-0000-0000-0000-000000000004', 'M1', 'MID', 6.0),
  ('c2000000-0000-0000-0000-000000000009', 'd2000000-0000-0000-0000-000000000004', 'M2', 'MID', 6.0),
  ('c2000000-0000-0000-0000-000000000010', 'd2000000-0000-0000-0000-000000000005', 'M3', 'MID', 6.5),
  ('c2000000-0000-0000-0000-000000000011', 'd2000000-0000-0000-0000-000000000005', 'M4', 'MID', 6.5),
  ('c2000000-0000-0000-0000-000000000012', 'd2000000-0000-0000-0000-000000000006', 'M5', 'MID', 7.0),
  ('c2000000-0000-0000-0000-000000000013', 'd2000000-0000-0000-0000-000000000004', 'F1', 'FWD', 8.0),
  ('c2000000-0000-0000-0000-000000000014', 'd2000000-0000-0000-0000-000000000006', 'F2', 'FWD', 9.0),
  ('c2000000-0000-0000-0000-000000000015', 'd2000000-0000-0000-0000-000000000005', 'F3', 'FWD', 10.0),
  -- market options
  ('c2000000-0000-0000-0000-000000000016', 'd2000000-0000-0000-0000-000000000006', 'MX', 'MID', 6.0),
  ('c2000000-0000-0000-0000-000000000017', 'd2000000-0000-0000-0000-000000000006', 'DEX', 'DEF', 15.0),
  ('c2000000-0000-0000-0000-000000000018', 'd2000000-0000-0000-0000-000000000004', 'DFULL', 'DEF', 5.0),
  ('c2000000-0000-0000-0000-000000000019', 'd2000000-0000-0000-0000-000000000003', 'DNEW', 'DEF', 4.0),
  ('c2000000-0000-0000-0000-000000000020', 'd2000000-0000-0000-0000-000000000004', 'DFULL2', 'DEF', 5.0),
  ('c2000000-0000-0000-0000-000000000021', 'd2000000-0000-0000-0000-000000000004', 'FFULL2', 'FWD', 8.0);

insert into public.uni_gameweeks (id, number, deadline, is_current)
values ('f2000000-0000-0000-0000-000000000999', 999, now() + interval '1 day', true);

insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, aud, role)
values ('e3000000-0000-0000-0000-000000000001', 'uni_home@kamsa.test',
  '{"provider":"email","providers":["email"]}', '{"team_name":"Home FC"}',
  'authenticated', 'authenticated');

select set_config('request.jwt.claims',
  '{"sub":"e3000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
set local role authenticated;

select lives_ok($$
  select public.uni_create_squad(
    'Home FC',
    string_to_array(
      'c2000000-0000-0000-0000-000000000001,c2000000-0000-0000-0000-000000000002,c2000000-0000-0000-0000-000000000003,c2000000-0000-0000-0000-000000000004,c2000000-0000-0000-0000-000000000005,c2000000-0000-0000-0000-000000000006,c2000000-0000-0000-0000-000000000007,c2000000-0000-0000-0000-000000000008,c2000000-0000-0000-0000-000000000009,c2000000-0000-0000-0000-000000000010,c2000000-0000-0000-0000-000000000011,c2000000-0000-0000-0000-000000000012,c2000000-0000-0000-0000-000000000013,c2000000-0000-0000-0000-000000000014,c2000000-0000-0000-0000-000000000015',
      ',')::uuid[],
    string_to_array(
      'c2000000-0000-0000-0000-000000000001,c2000000-0000-0000-0000-000000000003,c2000000-0000-0000-0000-000000000004,c2000000-0000-0000-0000-000000000005,c2000000-0000-0000-0000-000000000006,c2000000-0000-0000-0000-000000000008,c2000000-0000-0000-0000-000000000009,c2000000-0000-0000-0000-000000000010,c2000000-0000-0000-0000-000000000011,c2000000-0000-0000-0000-000000000013,c2000000-0000-0000-0000-000000000014',
      ',')::uuid[],
    string_to_array(
      'c2000000-0000-0000-0000-000000000002,c2000000-0000-0000-0000-000000000007,c2000000-0000-0000-0000-000000000012,c2000000-0000-0000-0000-000000000015',
      ',')::uuid[])
$$, 'base squad created');

select is(
  (select bank from public.uni_squads where user_id = 'e3000000-0000-0000-0000-000000000001')::text,
  '10.0', 'bank starts at 10.0m');

-- ---------------------------------------------------------------------------
-- lineup
-- ---------------------------------------------------------------------------
select lives_ok($$
  select public.uni_set_lineup(
    string_to_array(
      'c2000000-0000-0000-0000-000000000001,c2000000-0000-0000-0000-000000000003,c2000000-0000-0000-0000-000000000004,c2000000-0000-0000-0000-000000000005,c2000000-0000-0000-0000-000000000007,c2000000-0000-0000-0000-000000000008,c2000000-0000-0000-0000-000000000009,c2000000-0000-0000-0000-000000000010,c2000000-0000-0000-0000-000000000011,c2000000-0000-0000-0000-000000000013,c2000000-0000-0000-0000-000000000014',
      ',')::uuid[],
    string_to_array(
      'c2000000-0000-0000-0000-000000000002,c2000000-0000-0000-0000-000000000006,c2000000-0000-0000-0000-000000000012,c2000000-0000-0000-0000-000000000015',
      ',')::uuid[])
$$, 'same-position starter/sub swap accepted');

select is(
  (select is_starter from public.uni_squad_players sp
   join public.uni_squads s on s.id = sp.squad_id
   where s.user_id = 'e3000000-0000-0000-0000-000000000001'
     and sp.player_id = 'c2000000-0000-0000-0000-000000000007'),
  true, 'bench DEF promoted to the XI');
select is(
  (select sub_order from public.uni_squad_players sp
   join public.uni_squads s on s.id = sp.squad_id
   where s.user_id = 'e3000000-0000-0000-0000-000000000001'
     and sp.player_id = 'c2000000-0000-0000-0000-000000000006'),
  2, 'swapped-out DEF takes bench slot 2');

select is(
  (select sp.slot::int from public.uni_squad_players sp
   join public.uni_squads s on s.id = sp.squad_id
   where s.user_id = 'e3000000-0000-0000-0000-000000000001'
     and sp.player_id = 'c2000000-0000-0000-0000-000000000007'),
   5, 'promoted DEF keeps the slot he was dropped into');
select is(
  (select sp.slot::int from public.uni_squad_players sp
   join public.uni_squads s on s.id = sp.squad_id
   where s.user_id = 'e3000000-0000-0000-0000-000000000001'
     and sp.player_id = 'c2000000-0000-0000-0000-000000000006'),
   13, 'benched DEF moves to the first bench slot');

select throws_ok($$
  select public.uni_set_lineup(
    string_to_array(
      'c2000000-0000-0000-0000-000000000001,c2000000-0000-0000-0000-000000000002,c2000000-0000-0000-0000-000000000003,c2000000-0000-0000-0000-000000000004,c2000000-0000-0000-0000-000000000005,c2000000-0000-0000-0000-000000000006,c2000000-0000-0000-0000-000000000008,c2000000-0000-0000-0000-000000000009,c2000000-0000-0000-0000-000000000010,c2000000-0000-0000-0000-000000000013,c2000000-0000-0000-0000-000000000014',
      ',')::uuid[],
    string_to_array(
      'c2000000-0000-0000-0000-000000000007,c2000000-0000-0000-0000-000000000011,c2000000-0000-0000-0000-000000000012,c2000000-0000-0000-0000-000000000015',
      ',')::uuid[])
$$, 'P0001', 'invalid_formation', 'two-goalkeeper lineup rejected');

select lives_ok($$
  select public.uni_set_lineup(
    string_to_array(
      'c2000000-0000-0000-0000-000000000001,c2000000-0000-0000-0000-000000000003,c2000000-0000-0000-0000-000000000004,c2000000-0000-0000-0000-000000000005,c2000000-0000-0000-0000-000000000006,c2000000-0000-0000-0000-000000000007,c2000000-0000-0000-0000-000000000008,c2000000-0000-0000-0000-000000000009,c2000000-0000-0000-0000-000000000010,c2000000-0000-0000-0000-000000000013,c2000000-0000-0000-0000-000000000014',
      ',')::uuid[],
    string_to_array(
      'c2000000-0000-0000-0000-000000000002,c2000000-0000-0000-0000-000000000011,c2000000-0000-0000-0000-000000000012,c2000000-0000-0000-0000-000000000015',
      ',')::uuid[])
$$, 'five-defender formation accepted with a mixed bench');

-- ---------------------------------------------------------------------------
-- captain
-- ---------------------------------------------------------------------------
select lives_ok($$
  select public.uni_set_captain(
    'c2000000-0000-0000-0000-000000000008',
    'c2000000-0000-0000-0000-000000000013')
$$, 'captain and vice set');

select is(
  (select count(*) from public.uni_squad_players sp
   join public.uni_squads s on s.id = sp.squad_id
   where s.user_id = 'e3000000-0000-0000-0000-000000000001'
     and sp.is_captain),
  1::bigint, 'exactly one captain');
select is(
  (select player_id from public.uni_squad_players sp
   join public.uni_squads s on s.id = sp.squad_id
   where s.user_id = 'e3000000-0000-0000-0000-000000000001'
     and sp.is_captain),
  'c2000000-0000-0000-0000-000000000008', 'M1 is captain');

select throws_ok($$
  select public.uni_set_captain(
    'c2000000-0000-0000-0000-000000000008',
    'c2000000-0000-0000-0000-000000000008')
$$, 'P0001', 'same_player', 'captain cannot equal vice');

select throws_ok($$
  select public.uni_set_captain(
    'c2000000-0000-0000-0000-000000000002', null)
$$, 'P0001', 'captain_not_starting', 'bench player cannot be captain');

-- Regression: NULL armbands used to write NULL into the NOT NULL flags.
select lives_ok($$
  select public.uni_set_captain(null, null)
$$, 'clearing captain and vice does not violate NOT NULL');

select is(
  (select count(*) from public.uni_squad_players sp
   join public.uni_squads s on s.id = sp.squad_id
   where s.user_id = 'e3000000-0000-0000-0000-000000000001'
     and (sp.is_captain or sp.is_vice)),
  0::bigint, 'both armbands cleared');

select lives_ok($$
  select public.uni_set_captain(
    'c2000000-0000-0000-0000-000000000008', null)
$$, 'captain without a vice is accepted');

select is(
  (select count(*) from public.uni_squad_players sp
   join public.uni_squads s on s.id = sp.squad_id
   where s.user_id = 'e3000000-0000-0000-0000-000000000001'
     and sp.is_vice),
  0::bigint, 'null vice is stored as false');

-- ---------------------------------------------------------------------------
-- transfers
-- ---------------------------------------------------------------------------
select throws_ok($$
  select public.uni_apply_transfers(
    array['c2000000-0000-0000-0000-000000000003']::uuid[],
    array['c2000000-0000-0000-0000-000000000016']::uuid[])
$$, 'P0001', 'position_mismatch', 'DEF cannot be replaced by MID');

select throws_ok($$
  select public.uni_apply_transfers(
    array['c2000000-0000-0000-0000-000000000003']::uuid[],
    array['c2000000-0000-0000-0000-000000000017']::uuid[])
$$, 'P0001', 'over_budget', '15.0m replacement with 10.0m bank rejected');

select throws_ok($$
  select public.uni_apply_transfers(
    array['c2000000-0000-0000-0000-000000000003',
          'c2000000-0000-0000-0000-000000000014']::uuid[],
    array['c2000000-0000-0000-0000-000000000018',
          'c2000000-0000-0000-0000-000000000021']::uuid[])
$$, 'P0001', 'max_4_per_club', 'fifth player from one club rejected');

select lives_ok($$
  select public.uni_apply_transfers(
    array['c2000000-0000-0000-0000-000000000003']::uuid[],
    array['c2000000-0000-0000-0000-000000000019']::uuid[])
$$, 'valid same-position transfer accepted');

select ok(not exists (
    select 1 from public.uni_squad_players sp
    join public.uni_squads s on s.id = sp.squad_id
    where s.user_id = 'e3000000-0000-0000-0000-000000000001'
      and sp.player_id = 'c2000000-0000-0000-0000-000000000003'),
  'sold player removed');
select ok(exists (
    select 1 from public.uni_squad_players sp
    join public.uni_squads s on s.id = sp.squad_id
    where s.user_id = 'e3000000-0000-0000-0000-000000000001'
      and sp.player_id = 'c2000000-0000-0000-0000-000000000019'),
  'bought player added');
select is(
  (select bank from public.uni_squads where user_id = 'e3000000-0000-0000-0000-000000000001')::text,
  '10.0', 'bank unchanged for a like-for-like deal');
select is(
  (select free_transfers from public.uni_squads
   where user_id = 'e3000000-0000-0000-0000-000000000001'),
  0, 'free transfer spent');

-- four from one club is allowed (paid hit; H4 becomes M1, M2, F1, DFULL)
select lives_ok($$
  select public.uni_apply_transfers(
    array['c2000000-0000-0000-0000-000000000005']::uuid[],
    array['c2000000-0000-0000-0000-000000000018']::uuid[])
$$, 'fourth player from one club accepted');

select is((
  select count(*) from public.uni_squad_players sp
  join public.uni_squads s on s.id = sp.squad_id
  join public.uni_players p on p.id = sp.player_id
  where s.user_id = 'e3000000-0000-0000-0000-000000000001'
    and p.club_id = 'd2000000-0000-0000-0000-000000000004'),
  4::bigint, 'four players from one club allowed');

-- second move (no free transfer left -> -4)
select lives_ok($$
  select public.uni_apply_transfers(
    array['c2000000-0000-0000-0000-000000000009']::uuid[],
    array['c2000000-0000-0000-0000-000000000016']::uuid[])
$$, 'paid transfer accepted');

select is(
  (select points_hit from public.uni_transfers
   where squad_id = (select id from public.uni_squads
                     where user_id = 'e3000000-0000-0000-0000-000000000001')
     and player_in_id = 'c2000000-0000-0000-0000-000000000016'),
  4, 'extra transfer logged as a 4-point hit');

-- ---------------------------------------------------------------------------
-- deadline lock
-- ---------------------------------------------------------------------------
reset role;
update public.uni_gameweeks set deadline = now() - interval '1 hour'
where number = 999;
set local role authenticated;

select throws_ok($$
  select public.uni_set_captain(null, null)
$$, 'P0001', 'deadline_passed', 'captain edit locked after the deadline');

select throws_ok($$
  select public.uni_apply_transfers(
    array['c2000000-0000-0000-0000-000000000004']::uuid[],
    array['c2000000-0000-0000-0000-000000000017']::uuid[])
$$, 'P0001', 'deadline_passed', 'transfers locked after the deadline');

select throws_ok($$
  select public.uni_set_lineup(
    array['c2000000-0000-0000-0000-000000000001']::uuid[],
    array['c2000000-0000-0000-0000-000000000002']::uuid[])
$$, 'P0001', 'deadline_passed', 'lineup locked after the deadline');

select * from finish();
rollback;