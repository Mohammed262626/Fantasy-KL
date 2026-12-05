-- pgTAP: squad building, lineup validation, transfers, deadline, RLS.
--
-- Runs against a freshly migrated local DB (`supabase test db`). Everything
-- happens in one transaction and is rolled back, so the demo seed is untouched.
--
-- Fixed fixture UUIDs:
--   teams   b0000000-…-0001 … 0006
--   players c0000000-…-0001 … 0023
--   GWs     d0000000-…-0001 (open, #1) / …-0002 (locked, #2)
--   users   e0000000-…-0001 (u1) / …-0002 (u2)

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

-- ---------------------------------------------------------------------------
-- Clean the gameweek-dependent demo rows so the clock is ours.
-- ---------------------------------------------------------------------------
delete from app.transfers;
delete from app.fixtures;          -- cascades player_gameweek_stats
delete from app.lineups;           -- cascades lineup_players
delete from app.entry_gameweek_results;
delete from app.gameweeks;

insert into app.real_teams (id, name, short_code) values
  ('b0000000-0000-0000-0000-000000000001', 'فريق الاختبار ١', 'T1'),
  ('b0000000-0000-0000-0000-000000000002', 'فريق الاختبار ٢', 'T2'),
  ('b0000000-0000-0000-0000-000000000003', 'فريق الاختبار ٣', 'T3'),
  ('b0000000-0000-0000-0000-000000000004', 'فريق الاختبار ٤', 'T4'),
  ('b0000000-0000-0000-0000-000000000005', 'فريق الاختبار ٥', 'T5'),
  ('b0000000-0000-0000-0000-000000000006', 'فريق الاختبار ٦', 'T6');

-- 2 GK / 5 DEF / 5 MID / 3 FWD, all at 6.5 = 97.5m, max 3 per club.
insert into app.players (id, team_id, name, position, price, status) values
  ('c0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001', 'GK 1',  'GK',  6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000002', 'GK 2',  'GK',  6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000001', 'DEF 1', 'DEF', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000004', 'b0000000-0000-0000-0000-000000000002', 'DEF 2', 'DEF', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000005', 'b0000000-0000-0000-0000-000000000003', 'DEF 3', 'DEF', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000006', 'b0000000-0000-0000-0000-000000000004', 'DEF 4', 'DEF', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000007', 'b0000000-0000-0000-0000-000000000005', 'DEF 5', 'DEF', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000008', 'b0000000-0000-0000-0000-000000000001', 'MID 1', 'MID', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000009', 'b0000000-0000-0000-0000-000000000002', 'MID 2', 'MID', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000010', 'b0000000-0000-0000-0000-000000000003', 'MID 3', 'MID', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000011', 'b0000000-0000-0000-0000-000000000004', 'MID 4', 'MID', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000012', 'b0000000-0000-0000-0000-000000000005', 'MID 5', 'MID', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000013', 'b0000000-0000-0000-0000-000000000003', 'FWD 1', 'FWD', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000014', 'b0000000-0000-0000-0000-000000000004', 'FWD 2', 'FWD', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000015', 'b0000000-0000-0000-0000-000000000006', 'FWD 3', 'FWD', 6.5, 'available'),
  -- extras used only by negative / transfer cases
  ('c0000000-0000-0000-0000-000000000016', 'b0000000-0000-0000-0000-000000000001', 'MID X (4th T1)', 'MID', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000029', 'b0000000-0000-0000-0000-000000000001', 'MID X (5th T1)', 'MID', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000017', 'b0000000-0000-0000-0000-000000000002', 'DEF X (6th DEF)', 'DEF', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000018', 'b0000000-0000-0000-0000-000000000004', 'FWD X (unavailable)', 'FWD', 6.5, 'unavailable'),
  ('c0000000-0000-0000-0000-000000000024', 'b0000000-0000-0000-0000-000000000006', 'FWD X (injured)', 'FWD', 6.5, 'injured'),
  ('c0000000-0000-0000-0000-000000000025', 'b0000000-0000-0000-0000-000000000006', 'DEF X (expensive 1)', 'DEF', 15.0, 'available'),
  ('c0000000-0000-0000-0000-000000000026', 'b0000000-0000-0000-0000-000000000006', 'DEF X (expensive 2)', 'DEF', 15.0, 'available'),
  ('c0000000-0000-0000-0000-000000000027', 'b0000000-0000-0000-0000-000000000006', 'DEF X (batch 1)', 'DEF', 8.5, 'available'),
  ('c0000000-0000-0000-0000-000000000028', 'b0000000-0000-0000-0000-000000000006', 'DEF X (batch 2)', 'DEF', 8.5, 'available'),
  ('c0000000-0000-0000-0000-000000000019', 'b0000000-0000-0000-0000-000000000005', 'DEF IN 1', 'DEF', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000020', 'b0000000-0000-0000-0000-000000000005', 'MID IN 2', 'MID', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000021', 'b0000000-0000-0000-0000-000000000001', 'FWD X (club full)', 'FWD', 6.5, 'available'),
  ('c0000000-0000-0000-0000-000000000022', 'b0000000-0000-0000-0000-000000000006', 'FWD X (expensive)', 'FWD', 15.0, 'available'),
  ('c0000000-0000-0000-0000-000000000023', 'b0000000-0000-0000-0000-000000000006', 'MID X (wrong pos)', 'MID', 6.5, 'available');

insert into app.gameweeks (id, number, title, starts_at, deadline_at) values
  ('d0000000-0000-0000-0000-000000000001', 1, 'GW test open', now() + interval '1 hour', now() + interval '1 day'),
  ('d0000000-0000-0000-0000-000000000002', 2, 'GW test locked', now() - interval '2 days', now() - interval '1 hour');

insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, aud, role) values
  ('e0000000-0000-0000-0000-000000000001', 'pg_u1@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"pg_u1","display_name":"PG U1","batch":"29"}',
   'authenticated', 'authenticated'),
  ('e0000000-0000-0000-0000-000000000002', 'pg_u2@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"pg_u2","display_name":"PG U2","batch":"29"}',
   'authenticated', 'authenticated'),
  ('e0000000-0000-0000-0000-000000000003', 'pg_u3@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"pg_u3","display_name":"PG U3","batch":"29"}',
   'authenticated', 'authenticated');

-- ---------------------------------------------------------------------------
-- u1 session
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"e0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
set local role authenticated;

-- ===== entry creation =====================================================
select lives_ok($$select app.create_my_entry('فريقي')$$, 'create_my_entry succeeds');
select is((select count(*) from app.entries where user_id = auth.uid()), 1::bigint,
  'exactly one entry for the user');
select throws_ok($$select app.create_my_entry('فريقي ٢')$$,
  'P0001', 'entry already exists', 'a second entry is rejected');

-- ===== public wrappers (PostgREST exposes only `public`) ==================
select has_function('public', 'apply_transfers',
  array['jsonb', 'text', 'uuid', 'uuid'], 'public.apply_transfers exists');
select has_function('public', 'create_my_entry',
  array['text'], 'public.create_my_entry exists');
select has_function('public', 'squad_add_player',
  array['uuid'], 'public.squad_add_player exists');
select has_function('public', 'squad_remove_player',
  array['uuid'], 'public.squad_remove_player exists');
select has_function('public', 'validate_and_save_lineup',
  array['uuid', 'uuid', 'uuid', 'text', 'uuid[]', 'uuid[]'],
  'public.validate_and_save_lineup exists');

select throws_ok($$select public.apply_transfers('[]'::jsonb)$$,
  'P0001', 'no_transfers', 'the wrapper delegates to app.apply_transfers');

-- ===== squad rules ========================================================
select lives_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000001')$$, 'add GK1');
select lives_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000003')$$, 'add DEF1');
select lives_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000008')$$, 'add MID1');

select lives_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000016')$$,
  'the 4th player from the same batch is allowed');
select throws_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000029')$$,
  'P0001', 'max_4_per_batch', 'a 5th player from the same batch is rejected');

select lives_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000004')$$, 'add DEF2');
select lives_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000005')$$, 'add DEF3');
select lives_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000006')$$, 'add DEF4');
select lives_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000007')$$, 'add DEF5');

select throws_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000017')$$,
  'P0001', 'position_quota_reached', 'a 6th defender is rejected');
select throws_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000018')$$,
  'P0001', 'player_unavailable', 'an injured player is rejected');
select throws_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000001')$$,
  'P0001', 'player_already_in_squad', 'a duplicate player is rejected');

select lives_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000002')$$, 'add GK2');
select lives_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000009')$$, 'add MID2');
select lives_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000010')$$, 'add MID3');
select lives_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000011')$$, 'add MID4');
select lives_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000013')$$, 'add FWD1');
select lives_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000014')$$, 'add FWD2');
select lives_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000015')$$, 'add FWD3');

select is((select count(*) from app.squad_players), 15::bigint, 'squad has 15 players');
select throws_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000019')$$,
  'P0001', 'squad_full', 'a 16th player is rejected');

-- ===== lineup validation ==================================================
-- starters: GK1, DEF1-4, MID1-3, FWD1-3 (1 GK / 4 DEF / 3 MID / 3 FWD)
-- bench:    GK2, DEF5, MID4, MID5
select throws_ok($$
  select app.validate_and_save_lineup(
    'd0000000-0000-0000-0000-000000000001',
    'c0000000-0000-0000-0000-000000000003',
    'c0000000-0000-0000-0000-000000000008',
    null::app.chip_type,
    array['c0000000-0000-0000-0000-000000000001',
          'c0000000-0000-0000-0000-000000000003',
          'c0000000-0000-0000-0000-000000000004',
          'c0000000-0000-0000-0000-000000000005',
          'c0000000-0000-0000-0000-000000000006',
          'c0000000-0000-0000-0000-000000000008',
          'c0000000-0000-0000-0000-000000000009',
          'c0000000-0000-0000-0000-000000000010',
          'c0000000-0000-0000-0000-000000000013',
          'c0000000-0000-0000-0000-000000000014',
          'c0000000-0000-0000-0000-000000000015']::uuid[],
    array['c0000000-0000-0000-0000-000000000002',
          'c0000000-0000-0000-0000-000000000007',
          'c0000000-0000-0000-0000-000000000011',
          'c0000000-0000-0000-0000-000000000016',
          'c0000000-0000-0000-0000-000000000002',
          'c0000000-0000-0000-0000-000000000007',
          'c0000000-0000-0000-0000-000000000011',
          'c0000000-0000-0000-0000-000000000016',
          'c0000000-0000-0000-0000-000000000002',
          'c0000000-0000-0000-0000-000000000007',
          'c0000000-0000-0000-0000-000000000011',
          'c0000000-0000-0000-0000-000000000016',
          'c0000000-0000-0000-0000-000000000002']::uuid[]
  )$$, 'P0001', 'bench must be 4 players', 'wrong bench size is rejected');

select throws_ok($$
  select app.validate_and_save_lineup(
    'd0000000-0000-0000-0000-000000000001',
    'c0000000-0000-0000-0000-000000000003',
    'c0000000-0000-0000-0000-000000000003',
    null::app.chip_type,
    array['c0000000-0000-0000-0000-000000000001',
          'c0000000-0000-0000-0000-000000000003',
          'c0000000-0000-0000-0000-000000000004',
          'c0000000-0000-0000-0000-000000000005',
          'c0000000-0000-0000-0000-000000000006',
          'c0000000-0000-0000-0000-000000000008',
          'c0000000-0000-0000-0000-000000000009',
          'c0000000-0000-0000-0000-000000000010',
          'c0000000-0000-0000-0000-000000000013',
          'c0000000-0000-0000-0000-000000000014',
          'c0000000-0000-0000-0000-000000000015']::uuid[],
    array['c0000000-0000-0000-0000-000000000002',
          'c0000000-0000-0000-0000-000000000007',
          'c0000000-0000-0000-0000-000000000011',
          'c0000000-0000-0000-0000-000000000016']::uuid[]
  )$$, 'P0001', 'captain and vice must differ', 'captain == vice is rejected');

select throws_ok($$
  select app.validate_and_save_lineup(
    'd0000000-0000-0000-0000-000000000001',
    'c0000000-0000-0000-0000-000000000007',
    'c0000000-0000-0000-0000-000000000008',
    null::app.chip_type,
    array['c0000000-0000-0000-0000-000000000001',
          'c0000000-0000-0000-0000-000000000003',
          'c0000000-0000-0000-0000-000000000004',
          'c0000000-0000-0000-0000-000000000005',
          'c0000000-0000-0000-0000-000000000006',
          'c0000000-0000-0000-0000-000000000008',
          'c0000000-0000-0000-0000-000000000009',
          'c0000000-0000-0000-0000-000000000010',
          'c0000000-0000-0000-0000-000000000013',
          'c0000000-0000-0000-0000-000000000014',
          'c0000000-0000-0000-0000-000000000015']::uuid[],
    array['c0000000-0000-0000-0000-000000000002',
          'c0000000-0000-0000-0000-000000000007',
          'c0000000-0000-0000-0000-000000000011',
          'c0000000-0000-0000-0000-000000000016']::uuid[]
  )$$, 'P0001', 'captain and vice must be starters', 'a bench captain is rejected');

select lives_ok($$
  select app.validate_and_save_lineup(
    'd0000000-0000-0000-0000-000000000001',
    'c0000000-0000-0000-0000-000000000003',
    'c0000000-0000-0000-0000-000000000008',
    null::app.chip_type,
    array['c0000000-0000-0000-0000-000000000001',
          'c0000000-0000-0000-0000-000000000003',
          'c0000000-0000-0000-0000-000000000004',
          'c0000000-0000-0000-0000-000000000005',
          'c0000000-0000-0000-0000-000000000006',
          'c0000000-0000-0000-0000-000000000008',
          'c0000000-0000-0000-0000-000000000009',
          'c0000000-0000-0000-0000-000000000010',
          'c0000000-0000-0000-0000-000000000013',
          'c0000000-0000-0000-0000-000000000014',
          'c0000000-0000-0000-0000-000000000015']::uuid[],
    array['c0000000-0000-0000-0000-000000000002',
          'c0000000-0000-0000-0000-000000000007',
          'c0000000-0000-0000-0000-000000000011',
          'c0000000-0000-0000-0000-000000000016']::uuid[]
  )$$, 'a valid lineup saves');

select is((select count(*) from app.lineup_players where is_starter), 11::bigint,
  '11 starters stored');
select is((select count(*) from app.lineup_players where not is_starter), 4::bigint,
  '4 bench players stored');
select is((select captain_player_id from app.lineups),
  'c0000000-0000-0000-0000-000000000003'::uuid, 'captain stored');

select lives_ok($$
  select app.validate_and_save_lineup(
    'd0000000-0000-0000-0000-000000000001',
    'c0000000-0000-0000-0000-000000000003',
    'c0000000-0000-0000-0000-000000000008',
    'wildcard',
    array['c0000000-0000-0000-0000-000000000001',
          'c0000000-0000-0000-0000-000000000003',
          'c0000000-0000-0000-0000-000000000004',
          'c0000000-0000-0000-0000-000000000005',
          'c0000000-0000-0000-0000-000000000006',
          'c0000000-0000-0000-0000-000000000008',
          'c0000000-0000-0000-0000-000000000009',
          'c0000000-0000-0000-0000-000000000010',
          'c0000000-0000-0000-0000-000000000013',
          'c0000000-0000-0000-0000-000000000014',
          'c0000000-0000-0000-0000-000000000015']::uuid[],
    array['c0000000-0000-0000-0000-000000000002',
          'c0000000-0000-0000-0000-000000000007',
          'c0000000-0000-0000-0000-000000000011',
          'c0000000-0000-0000-0000-000000000016']::uuid[]
  )$$, 'wildcard chip saves');

select throws_ok($$
  select app.validate_and_save_lineup(
    'd0000000-0000-0000-0000-000000000001',
    'c0000000-0000-0000-0000-000000000003',
    'c0000000-0000-0000-0000-000000000008',
    'wildcard',
    array['c0000000-0000-0000-0000-000000000001',
          'c0000000-0000-0000-0000-000000000003',
          'c0000000-0000-0000-0000-000000000004',
          'c0000000-0000-0000-0000-000000000005',
          'c0000000-0000-0000-0000-000000000006',
          'c0000000-0000-0000-0000-000000000008',
          'c0000000-0000-0000-0000-000000000009',
          'c0000000-0000-0000-0000-000000000010',
          'c0000000-0000-0000-0000-000000000013',
          'c0000000-0000-0000-0000-000000000014',
          'c0000000-0000-0000-0000-000000000015']::uuid[],
    array['c0000000-0000-0000-0000-000000000002',
          'c0000000-0000-0000-0000-000000000007',
          'c0000000-0000-0000-0000-000000000011',
          'c0000000-0000-0000-0000-000000000016']::uuid[]
  )$$, 'P0001', 'chip already used this season', 'a chip cannot be reused');

select throws_ok($$
  select app.validate_and_save_lineup(
    'd0000000-0000-0000-0000-000000000002',
    'c0000000-0000-0000-0000-000000000003',
    'c0000000-0000-0000-0000-000000000008',
    null::app.chip_type,
    array['c0000000-0000-0000-0000-000000000001',
          'c0000000-0000-0000-0000-000000000003',
          'c0000000-0000-0000-0000-000000000004',
          'c0000000-0000-0000-0000-000000000005',
          'c0000000-0000-0000-0000-000000000006',
          'c0000000-0000-0000-0000-000000000008',
          'c0000000-0000-0000-0000-000000000009',
          'c0000000-0000-0000-0000-000000000010',
          'c0000000-0000-0000-0000-000000000013',
          'c0000000-0000-0000-0000-000000000014',
          'c0000000-0000-0000-0000-000000000015']::uuid[],
    array['c0000000-0000-0000-0000-000000000002',
          'c0000000-0000-0000-0000-000000000007',
          'c0000000-0000-0000-0000-000000000011',
          'c0000000-0000-0000-0000-000000000016']::uuid[]
  )$$, 'P0001', 'lineup locked for this gameweek', 'locked GW rejects saves');

-- ===== transfers ==========================================================
-- The lineup save above stored the wildcard chip; clear it so these tests
-- exercise the normal (hit-charging) path.
reset role;
update app.lineups set chip = null
 where gameweek_id = 'd0000000-0000-0000-0000-000000000001';
select set_config('request.jwt.claims',
  '{"sub":"e0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select app.apply_transfers('[{"out":"c0000000-0000-0000-0000-000000000007","in":"c0000000-0000-0000-0000-000000000019"}]'::jsonb)$$,
  'first transfer applies');
select is((select points_hit from app.transfers where player_in = 'c0000000-0000-0000-0000-000000000019'), 0,
  'first transfer is inside the free bank');

select lives_ok($$select app.apply_transfers('[{"out":"c0000000-0000-0000-0000-000000000011","in":"c0000000-0000-0000-0000-000000000020"}]'::jsonb)$$,
  'second transfer applies');
select is((select points_hit from app.transfers where player_in = 'c0000000-0000-0000-0000-000000000020'), 4,
  'second transfer costs 4 points');

select is((select count(*) from app.lineup_players where player_id = 'c0000000-0000-0000-0000-000000000007'), 0::bigint,
  'transferred-out player leaves the lineup');
select is((select count(*) from app.lineup_players where player_id = 'c0000000-0000-0000-0000-000000000019'), 1::bigint,
  'transferred-in player takes the lineup slot');

-- ===== v2 rules: sell price, price drift, reversal, batch ================
select is(app.sell_price(6.5, 8.5), 7.5::numeric, 'sell price keeps half the profit');
select is(app.sell_price(6.5, 5.0), 5.0::numeric, 'sell price follows the market down');
select is(app.sell_price(6.0, 7.9), 6.9::numeric, 'sell price floors to 0.1');

select throws_ok($$select app.apply_transfers('[{"out":"c0000000-0000-0000-0000-000000000006","in":"c0000000-0000-0000-0000-000000000025","expected_buy_price":1.0}]'::jsonb)$$,
  'P0001', 'price_changed', 'stale buy price is rejected');

-- buying back the player sold in this GW cancels both transfers
select lives_ok($$select app.apply_transfers('[{"out":"c0000000-0000-0000-0000-000000000019","in":"c0000000-0000-0000-0000-000000000007"}]'::jsonb)$$,
  'buy-back transfer applies');
select is((select count(*) from app.transfers where reversed_by is not null), 2::bigint,
  'reversal marks both transfer rows');
select is((select coalesce(sum(points_hit), 0) from app.transfers), 0::bigint,
  'reversal refunds the hit');
select is((select count(*) from app.squad_players where player_id = 'c0000000-0000-0000-0000-000000000007'), 1::bigint,
  'the sold player returns to the squad');

-- each swap fits the budget alone, the pair does not (final-state validation)
select throws_ok($$select app.apply_transfers('[{"out":"c0000000-0000-0000-0000-000000000003","in":"c0000000-0000-0000-0000-000000000027"},{"out":"c0000000-0000-0000-0000-000000000004","in":"c0000000-0000-0000-0000-000000000028"}]'::jsonb)$$,
  'P0001', 'not_enough_budget', 'batch budget is validated on the final squad');

select throws_ok($$select app.apply_transfers('[{"out":"c0000000-0000-0000-0000-000000000013","in":"c0000000-0000-0000-0000-000000000023"}]'::jsonb)$$,
  'P0001', 'position_mismatch', 'cross-position transfer is rejected');
select is(
  (select count(*) from app.squad_players sp
     join app.players p on p.id = sp.player_id
    where sp.entry_id = (select id from app.entries where user_id = auth.uid())
      and p.team_id = 'b0000000-0000-0000-0000-000000000001'),
  4::bigint, 'the squad holds exactly four from batch 1 before the check');
select throws_ok($$select app.apply_transfers('[{"out":"c0000000-0000-0000-0000-000000000010","in":"c0000000-0000-0000-0000-000000000029"}]'::jsonb)$$,
  'P0001', 'max_4_per_batch', 'a 5th player from one batch is rejected on transfers');
select throws_ok($$select app.apply_transfers('[{"out":"c0000000-0000-0000-0000-000000000015","in":"c0000000-0000-0000-0000-000000000022"}]'::jsonb)$$,
  'P0001', 'not_enough_budget', 'budget is enforced on transfers');
select throws_ok($$select app.apply_transfers('[{"out":"c0000000-0000-0000-0000-000000000001","in":"c0000000-0000-0000-0000-000000000001"}]'::jsonb)$$,
  'P0001', 'invalid_transfer', 'self-transfer is rejected');

-- injury is a warning, not a block; `unavailable` still blocks
select set_config('request.jwt.claims',
  '{"sub":"e0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select app.create_my_entry('فريق U2')$$, 'u2 creates an entry');
select lives_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000024')$$,
  'an injured player can be signed (warning only)');

select set_config('request.jwt.claims',
  '{"sub":"e0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
set local role authenticated;

-- deadline: close the only open gameweek (as postgres, bypassing RLS)
reset role;
update app.gameweeks set deadline_at = now() - interval '1 minute' where number = 1;
select set_config('request.jwt.claims',
  '{"sub":"e0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
set local role authenticated;

select throws_ok($$select app.apply_transfers('[{"out":"c0000000-0000-0000-0000-000000000013","in":"c0000000-0000-0000-0000-000000000019"}]'::jsonb)$$,
  'P0001', 'no_open_gameweek', 'transfers are blocked after the deadline');

-- ===== RLS isolation ======================================================
select is((select count(*) from app.entries), 1::bigint, 'u1 sees own entry');
select is((select count(*) from public.entries), 1::bigint, 'u1 sees one entry through the bridge view');

select set_config('request.jwt.claims',
  '{"sub":"e0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
set local role authenticated;

select is((select count(*) from app.entries), 1::bigint, 'u2 sees only its own entry');
select is((select count(*) from app.entries where user_id = 'e0000000-0000-0000-0000-000000000001'), 0::bigint,
  'u2 cannot read u1 entries');
select is((select count(*) from public.entries), 1::bigint, 'u2 sees only its own entry through the bridge view');
select is((select count(*) from public.entries where user_id = 'e0000000-0000-0000-0000-000000000001'), 0::bigint,
  'u2 cannot read u1 entries through the bridge view');
-- Direct table writes are not granted at all — all mutations go through RPCs.
select throws_ok($$
  update app.entries set name = 'hacked'
   where user_id = 'e0000000-0000-0000-0000-000000000001'
  returning 1
$$, '42501', null, 'u2 cannot update entries directly (no grant)');
select throws_ok($$
  update app.squad_players set purchased_price = 0
   where entry_id = (select id from app.entries
                      where user_id = 'e0000000-0000-0000-0000-000000000001')
  returning 1
$$, '42501', null, 'u2 cannot update squad rows directly (no grant)');
-- u3 has no entry: even with a closed window, the entry check comes first
select set_config('request.jwt.claims',
  '{"sub":"e0000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select app.squad_add_player('c0000000-0000-0000-0000-000000000019')$$,
  'P0001', 'no_fantasy_entry', 'RPCs are scoped to auth.uid()');

select * from finish();
rollback;