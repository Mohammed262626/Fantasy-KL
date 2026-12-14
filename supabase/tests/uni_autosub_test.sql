-- pgTAP: server-side auto-substitutions (migrations 0066, 0067).
--   uni_autosubs()      the engine: gate + rules
--   uni_squad_gameweek() the Points-screen read model (arrows, effective captain)
--   uni_calculate_gameweek() stores the pairs, idempotently
-- IDs use c6/d6/e6/a6/b6/f6 prefixes to stay isolated from other suites.

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

-- ---------------------------------------------------------------------------
-- fixture
-- ---------------------------------------------------------------------------
delete from public.uni_gameweeks where id::text like 'f6000000-%';
delete from public.uni_squads where id::text like 'a6000000-%';
delete from public.uni_player_stats where player_id::text like 'c6000000-%';
delete from auth.users where id::text like 'e6000000-%';
delete from public.uni_players where id::text like 'c6000000-%';
delete from public.uni_clubs where id::text like 'd6000000-%';

insert into public.uni_clubs (id, name, short_name) values
  ('d6000000-0000-0000-0000-000000000001', 'S1', 'S1'),
  ('d6000000-0000-0000-0000-000000000002', 'S2', 'S2'),
  ('d6000000-0000-0000-0000-000000000003', 'S3', 'S3'),
  ('d6000000-0000-0000-0000-000000000004', 'S4', 'S4'),
  ('d6000000-0000-0000-0000-000000000005', 'S5', 'S5'),
  ('d6000000-0000-0000-0000-000000000006', 'S6', 'S6');

-- A legal 3-4-3: GK1; DEF1..3; MID1..4; FWD1..3. Bench: GK2, DEF5, MID5, FWD4.
insert into public.uni_players (id, club_id, name, position, price) values
  ('c6000000-0000-0000-0000-000000000001', 'd6000000-0000-0000-0000-000000000001', 'GK1',  'GK',  4.0),
  ('c6000000-0000-0000-0000-000000000002', 'd6000000-0000-0000-0000-000000000001', 'DEF1', 'DEF', 4.0),
  ('c6000000-0000-0000-0000-000000000003', 'd6000000-0000-0000-0000-000000000002', 'DEF2', 'DEF', 4.0),
  ('c6000000-0000-0000-0000-000000000004', 'd6000000-0000-0000-0000-000000000003', 'DEF3', 'DEF', 4.0),
  ('c6000000-0000-0000-0000-000000000005', 'd6000000-0000-0000-0000-000000000002', 'MID1', 'MID', 4.0),
  ('c6000000-0000-0000-0000-000000000006', 'd6000000-0000-0000-0000-000000000003', 'MID2', 'MID', 4.0),
  ('c6000000-0000-0000-0000-000000000007', 'd6000000-0000-0000-0000-000000000004', 'MID3', 'MID', 4.0),
  ('c6000000-0000-0000-0000-000000000008', 'd6000000-0000-0000-0000-000000000005', 'MID4', 'MID', 4.0),
  ('c6000000-0000-0000-0000-000000000009', 'd6000000-0000-0000-0000-000000000004', 'FWD1', 'FWD', 4.0),
  ('c6000000-0000-0000-0000-000000000010', 'd6000000-0000-0000-0000-000000000005', 'FWD2', 'FWD', 4.0),
  ('c6000000-0000-0000-0000-000000000011', 'd6000000-0000-0000-0000-000000000006', 'FWD3', 'FWD', 4.0),
  ('c6000000-0000-0000-0000-000000000012', 'd6000000-0000-0000-0000-000000000006', 'GK2',  'GK',  4.0),
  ('c6000000-0000-0000-0000-000000000013', 'd6000000-0000-0000-0000-000000000001', 'DEF5', 'DEF', 4.0),
  ('c6000000-0000-0000-0000-000000000014', 'd6000000-0000-0000-0000-000000000003', 'MID5', 'MID', 4.0),
  ('c6000000-0000-0000-0000-000000000015', 'd6000000-0000-0000-0000-000000000004', 'FWD4', 'FWD', 4.0);

-- One gameweek per scenario so player stats (which are per gameweek) can differ.
insert into public.uni_gameweeks (id, number, deadline, is_current) values
  ('f6000000-0000-0000-0000-000000000991', 991, now() - interval '7 days', false), -- captain absent
  ('f6000000-0000-0000-0000-000000000992', 992, now() - interval '7 days', false), -- bench blanked
  ('f6000000-0000-0000-0000-000000000993', 993, now() - interval '7 days', false), -- booked starter
  ('f6000000-0000-0000-0000-000000000994', 994, now() - interval '7 days', false), -- formation limit
  ('f6000000-0000-0000-0000-000000000995', 995, now() - interval '1 day',  false), -- fixture scheduled
  ('f6000000-0000-0000-0000-000000000996', 996, now() - interval '1 day',  false); -- every fixture played

insert into public.uni_fixtures (id, gameweek_id, home_club_id, away_club_id, kickoff_at, status) values
  ('b6000000-0000-0000-0000-000000000995', 'f6000000-0000-0000-0000-000000000995',
   'd6000000-0000-0000-0000-000000000001', 'd6000000-0000-0000-0000-000000000002',
   now() + interval '1 day', 'scheduled'),
  ('b6000000-0000-0000-0000-000000000996', 'f6000000-0000-0000-0000-000000000996',
   'd6000000-0000-0000-0000-000000000001', 'd6000000-0000-0000-0000-000000000002',
   now() - interval '1 day', 'played'),
  ('b6000000-0000-0000-0000-000000000993', 'f6000000-0000-0000-0000-000000000993',
   'd6000000-0000-0000-0000-000000000001', 'd6000000-0000-0000-0000-000000000002',
   now() - interval '2 days', 'played'),
  ('b6000000-0000-0000-0000-000000000992', 'f6000000-0000-0000-0000-000000000992',
   'd6000000-0000-0000-0000-000000000001', 'd6000000-0000-0000-0000-000000000002',
   now() - interval '3 days', 'played'),
  ('b6000000-0000-0000-0000-000000000991', 'f6000000-0000-0000-0000-000000000991',
   'd6000000-0000-0000-0000-000000000001', 'd6000000-0000-0000-0000-000000000002',
   now() - interval '4 days', 'played');
-- 994 has no fixture at all: it must count as finished.

-- one manager per squad (uni_squads.user_id is unique)
insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, aud, role)
select ('e6000000-0000-0000-0000-00000000000' || n)::uuid,
       'uni_autosub' || n || '@kamsa.test',
       '{"provider":"email","providers":["email"]}',
       ('{"username":"uni_autosub' || n || '","display_name":"Uni Autosub ' || n || '"}')::jsonb,
       'authenticated', 'authenticated'
from generate_series(1, 6) n;

insert into public.uni_squads (id, user_id, name, bank, free_transfers)
select ('a6000000-0000-0000-0000-00000000000' || n)::uuid,
       ('e6000000-0000-0000-0000-00000000000' || n)::uuid,
       (array['Core','Gated','Formation','Booked','Captain','Blank'])[n],
       100.0, 1
from generate_series(1, 6) n;

-- Every squad fields the same legal 3-4-3 with the same bench order.
insert into public.uni_squad_picks
  (gameweek_id, squad_id, player_id, is_starter, is_captain, is_vice, slot, sub_order, purchase_price)
select gw.id, s.id, p.player_id, p.is_starter, p.is_captain, p.is_vice, p.slot, p.sub_order, 4.0
from public.uni_gameweeks gw
cross join public.uni_squads s
cross join (values
  ('c6000000-0000-0000-0000-000000000001'::uuid, true,  false, false, 1,    null::smallint),
  ('c6000000-0000-0000-0000-000000000002'::uuid, true,  false, false, 2,    null),
  ('c6000000-0000-0000-0000-000000000003'::uuid, true,  false, false, 3,    null),
  ('c6000000-0000-0000-0000-000000000004'::uuid, true,  false, false, 4,    null),
  ('c6000000-0000-0000-0000-000000000005'::uuid, true,  false, false, 5,    null),
  ('c6000000-0000-0000-0000-000000000006'::uuid, true,  false, false, 6,    null),
  ('c6000000-0000-0000-0000-000000000007'::uuid, true,  false, false, 7,    null),
  ('c6000000-0000-0000-0000-000000000008'::uuid, true,  false, false, 8,    null),
  ('c6000000-0000-0000-0000-000000000009'::uuid, true,  true,  false, 9,    null),
  ('c6000000-0000-0000-0000-000000000010'::uuid, true,  false, true,  10,   null),
  ('c6000000-0000-0000-0000-000000000011'::uuid, true,  false, false, 11,   null),
  ('c6000000-0000-0000-0000-000000000012'::uuid, false, false, false, null, 1),
  ('c6000000-0000-0000-0000-000000000014'::uuid, false, false, false, null, 2),
  ('c6000000-0000-0000-0000-000000000013'::uuid, false, false, false, null, 3),
  ('c6000000-0000-0000-0000-000000000015'::uuid, false, false, false, null, 4)
) as p(player_id, is_starter, is_captain, is_vice, slot, sub_order)
where gw.id::text like 'f6000000-%' and s.id::text like 'a6000000-%';

-- everyone plays a full game with 2 points, then the scenarios blank players out
insert into public.uni_player_stats (gameweek_id, player_id, minutes, points)
select gw.id, p.id, 90, 2
from public.uni_gameweeks gw
cross join public.uni_players p
where gw.id::text like 'f6000000-%' and p.id::text like 'c6000000-%';

-- 996 core: GK1, DEF1, MID1 blank; the whole bench features
update public.uni_player_stats set minutes = 0
 where gameweek_id = 'f6000000-0000-0000-0000-000000000996'
   and player_id in ('c6000000-0000-0000-0000-000000000001',
                     'c6000000-0000-0000-0000-000000000002',
                     'c6000000-0000-0000-0000-000000000005');
-- 995 gate: an absent starter and a bench player who featured
update public.uni_player_stats set minutes = 0
 where gameweek_id = 'f6000000-0000-0000-0000-000000000995'
   and player_id = 'c6000000-0000-0000-0000-000000000002';
-- 994 formation: all three DEF blank, only MID5/FWD4/GK2 on the bench featured
update public.uni_player_stats set minutes = 0
 where gameweek_id = 'f6000000-0000-0000-0000-000000000994'
   and player_id in ('c6000000-0000-0000-0000-000000000002',
                     'c6000000-0000-0000-0000-000000000003',
                     'c6000000-0000-0000-0000-000000000004',
                     'c6000000-0000-0000-0000-000000000013');
-- 993 booked: DEF1 played 0 but was booked, DEF5 featured
update public.uni_player_stats set minutes = 0, yellow_cards = 1
 where gameweek_id = 'f6000000-0000-0000-0000-000000000993'
   and player_id = 'c6000000-0000-0000-0000-000000000002';
-- 991 captain: the captain blanks, the vice plays, FWD4 features
update public.uni_player_stats set minutes = 0
 where gameweek_id = 'f6000000-0000-0000-0000-000000000991'
   and player_id = 'c6000000-0000-0000-0000-000000000009';
update public.uni_player_stats set points = 6
 where gameweek_id = 'f6000000-0000-0000-0000-000000000991'
   and player_id = 'c6000000-0000-0000-0000-000000000010';
-- 992 blank bench: DEF1 blanks and nobody on the bench featured
update public.uni_player_stats set minutes = 0
 where gameweek_id = 'f6000000-0000-0000-0000-000000000992'
   and player_id in ('c6000000-0000-0000-0000-000000000002',
                     'c6000000-0000-0000-0000-000000000012',
                     'c6000000-0000-0000-0000-000000000013',
                     'c6000000-0000-0000-0000-000000000014',
                     'c6000000-0000-0000-0000-000000000015');

-- ===========================================================================
-- the engine
-- ===========================================================================
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"e6000000-0000-0000-0000-000000000001","role":"authenticated"}', true);

select is(
  (select count(*) from public.uni_autosubs(
     'f6000000-0000-0000-0000-000000000995',
     'a6000000-0000-0000-0000-000000000002')),
  0::bigint,
  'no subs while a fixture in the gameweek is still to be played');

select is(
  (select count(*) from public.uni_autosubs(
     'f6000000-0000-0000-0000-000000000996',
     'a6000000-0000-0000-0000-000000000001')),
  3::bigint,
  'three absent starters are replaced once every fixture is finished');

select is(
  (select string_agg(out_player_id::text || '>' || in_player_id::text, ',' order by sub_order)
   from public.uni_autosubs(
     'f6000000-0000-0000-0000-000000000996',
     'a6000000-0000-0000-0000-000000000001')),
  'c6000000-0000-0000-0000-000000000001>c6000000-0000-0000-0000-000000000012,'
  'c6000000-0000-0000-0000-000000000005>c6000000-0000-0000-0000-000000000014,'
  'c6000000-0000-0000-0000-000000000002>c6000000-0000-0000-0000-000000000013',
  'GK goes to the bench GK, and outfielders follow bench order');

select is(
  (select count(*) from public.uni_autosubs(
     'f6000000-0000-0000-0000-000000000994',
     'a6000000-0000-0000-0000-000000000003')),
  0::bigint,
  'a DEF is not replaced when it would leave fewer than three DEF');

-- 0067: the guard must see the substitutes already brought on. On a 3-4-3,
-- with DEF5 already on the pitch, swapping an absent DEF2 for MID5 keeps the
-- back three intact and is legal; ignoring DEF5 would wrongly block it.
select is(
  public.uni_autosub_legal_picks(
    'f6000000-0000-0000-0000-000000000994',
    'a6000000-0000-0000-0000-000000000003',
    'c6000000-0000-0000-0000-000000000003',  -- DEF2 out
    'c6000000-0000-0000-0000-000000000014',  -- MID5 in
    '{}'::uuid[],
    array['c6000000-0000-0000-0000-000000000013']::uuid[]),  -- DEF5 already on
  true,
  'the guard counts a substitute already on and allows the next legal sub');

select is(
  public.uni_autosub_legal_picks(
    'f6000000-0000-0000-0000-000000000994',
    'a6000000-0000-0000-0000-000000000003',
    'c6000000-0000-0000-0000-000000000003',
    'c6000000-0000-0000-0000-000000000014',
    '{}'::uuid[]),
  false,
  'without the already-on substitute the same sub is (wrongly) blocked');

select is(
  (select count(*) from public.uni_autosubs(
     'f6000000-0000-0000-0000-000000000993',
     'a6000000-0000-0000-0000-000000000004')),
  0::bigint,
  'a booked starter who played no minutes is kept');

select is(
  (select count(*) from public.uni_autosubs(
     'f6000000-0000-0000-0000-000000000992',
     'a6000000-0000-0000-0000-000000000006')),
  0::bigint,
  'no subs when nobody on the bench featured');

select is(
  (select count(*) from public.uni_autosubs(
     'f6000000-0000-0000-0000-000000000991',
     'a6000000-0000-0000-0000-000000000005')),
  1::bigint,
  'the absent captain is replaced from the bench');

-- ===========================================================================
-- the read model
-- ===========================================================================
select is(
  (select count(*) from public.uni_squad_gameweek(
     'a6000000-0000-0000-0000-000000000001',
     'f6000000-0000-0000-0000-000000000996') where sub_in),
  3::bigint, 'read model marks the three substitutes that came on');

select is(
  (select count(*) from public.uni_squad_gameweek(
     'a6000000-0000-0000-0000-000000000001',
     'f6000000-0000-0000-0000-000000000996') where sub_out),
  3::bigint, 'read model marks the three starters that went off');

select is(
  (select count(*) from public.uni_squad_gameweek(
     'a6000000-0000-0000-0000-000000000001',
     'f6000000-0000-0000-0000-000000000996')
   where is_starter and not was_starter),
  3::bigint, 'substitutes become effective starters in the read model');

select is(
  (select subs_applied from public.uni_squad_gameweek(
     'a6000000-0000-0000-0000-000000000001',
     'f6000000-0000-0000-0000-000000000996') limit 1),
  true, 'read model reports substitutions applied on a finished gameweek');

select is(
  (select bool_and(not sub_in and not sub_out) from public.uni_squad_gameweek(
     'a6000000-0000-0000-0000-000000000002',
     'f6000000-0000-0000-0000-000000000995')),
  true, 'read model shows no arrows while the gameweek is still running');

select is(
  (select subs_applied from public.uni_squad_gameweek(
     'a6000000-0000-0000-0000-000000000002',
     'f6000000-0000-0000-0000-000000000995') limit 1),
  false, 'read model flags substitutions as not yet applied');

select is(
  (select player_id from public.uni_squad_gameweek(
     'a6000000-0000-0000-0000-000000000005',
     'f6000000-0000-0000-0000-000000000991') where is_captain),
  'c6000000-0000-0000-0000-000000000010'::uuid,
  'the vice-captain takes the armband when the captain blanked');

-- ===========================================================================
-- the admin button stores the pairs, idempotently
-- ===========================================================================
reset role;
insert into app.profiles (id, username, display_name, batch, role)
values ('e6000000-0000-0000-0000-000000000001', 'uni_autosub', 'Uni Autosub', 'N/A', 'admin')
on conflict (id) do update set role = 'admin';
set local role authenticated;

select lives_ok($$
  select public.uni_calculate_gameweek('f6000000-0000-0000-0000-000000000996')
$$, 'admin can calculate the gameweek');

select is(
  (select count(*) from public.uni_squad_subs
   where gameweek_id = 'f6000000-0000-0000-0000-000000000996'
     and squad_id = 'a6000000-0000-0000-0000-000000000001'),
  3::bigint, 'substitutions are stored for the squad');

select is(
  (select auto_subs from public.uni_squad_results
   where gameweek_id = 'f6000000-0000-0000-0000-000000000996'
     and squad_id = 'a6000000-0000-0000-0000-000000000001'),
  3, 'the stored result records the substitution count');

select is(
  (select count(*) from public.uni_squad_subs
   where gameweek_id = 'f6000000-0000-0000-0000-000000000996'
     and squad_id = 'a6000000-0000-0000-0000-000000000001'
     and sub_order is not null),
  3::bigint, 'each stored substitution keeps its bench order');

select lives_ok($$
  select public.uni_calculate_gameweek('f6000000-0000-0000-0000-000000000996')
$$, 'recalculation is safe to run again');

select is(
  (select count(*) from public.uni_squad_subs
   where gameweek_id = 'f6000000-0000-0000-0000-000000000996'
     and squad_id = 'a6000000-0000-0000-0000-000000000001'),
  3::bigint, 'recalculation does not duplicate the stored substitutions');

select * from finish();
rollback;
