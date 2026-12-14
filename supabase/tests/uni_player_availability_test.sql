-- pgTAP: player availability — status domain, helpers, reason + return GW.
-- Covers 0058.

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
  ('c0000000-0000-0000-0000-00000000000a'::uuid, 'Batch A', 'A');

select set_config('request.jwt.claims',
  '{"sub":"e0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
set local role authenticated;

-- ---- status domain ---------------------------------------------------------
insert into public.uni_players (club_id, name, position, price, status, status_note, return_gameweek) values
  ('c0000000-0000-0000-0000-00000000000a'::uuid, 'A Available', 'MID', 5.0, 'available', null, null),
  ('c0000000-0000-0000-0000-00000000000a'::uuid, 'A Probe', 'MID', 5.0, 'available', null, null),
  ('c0000000-0000-0000-0000-00000000000a'::uuid, 'A Doubtful', 'MID', 5.0, 'doubtful', 'Knock', null),
  ('c0000000-0000-0000-0000-00000000000a'::uuid, 'A Injured', 'MID', 5.0, 'injured', 'Hamstring', 5),
  ('c0000000-0000-0000-0000-00000000000a'::uuid, 'A Suspended', 'MID', 5.0, 'suspended', 'Red card', null),
  ('c0000000-0000-0000-0000-00000000000a'::uuid, 'A Out', 'MID', 5.0, 'unavailable', null, null);

select lives_ok($$
  update public.uni_players set status = 'injured'
   where name = 'A Probe'
$$, 'injured is an accepted status');

select throws_ok($$
  update public.uni_players set status = 'retired'
   where name = 'A Probe'
$$, '23514', null, 'an unknown status is rejected by the check');

select throws_ok($$
  update public.uni_players set return_gameweek = 0
   where name = 'A Probe'
$$, '23514', null, 'a return gameweek must be positive');

select is((select status_note from public.uni_players where name = 'A Injured'),
  'Hamstring', 'the reason is stored');
select is((select return_gameweek from public.uni_players where name = 'A Injured'),
  5, 'the return gameweek is stored');

-- ---- helper mapping --------------------------------------------------------
select is(public.uni_player_status_code('suspended'), 'S', 'code: suspended -> S');
select is(public.uni_player_status_code('injured'), 'I', 'code: injured -> I');
select is(public.uni_player_status_code('doubtful'), 'D', 'code: doubtful -> D');
select is(public.uni_player_status_code('unavailable'), 'OUT', 'code: unavailable -> OUT');
select is(public.uni_player_status_code('available'), 'OK', 'code: available -> OK');

select is(public.uni_player_status_rank('suspended'), 0, 'rank: suspended first');
select is(public.uni_player_status_rank('doubtful'), 3, 'rank: doubtful last of the problems');
select is(public.uni_player_status_rank('available'), 4, 'rank: available last');

-- ---- injury news -----------------------------------------------------------
select has_function('public', 'uni_injury_news', array['integer'],
  'public.uni_injury_news(int) exists');

select is((select return_gameweek from public.uni_injury_news(50)
            where player_name = 'A Injured'),
  5, 'injury news exposes the return gameweek');

select is((select status_note from public.uni_injury_news(50)
            where player_name = 'A Injured'),
  'Hamstring', 'injury news exposes the reason');

select is((select player_name from public.uni_injury_news(50) limit 1),
  'A Suspended', 'injury news orders the most severe first');

select is((select count(*)::int from public.uni_injury_news(50)
            where player_name = 'A Available'),
  0, 'a fully available player with no note is hidden');

-- ---- non-admin -------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"e0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);

select is(public.uni_player_status_code('suspended'), 'S',
  'the status helper is readable by any signed-in user');
select ok((select count(*) from public.uni_injury_news(50)) > 0,
  'any signed-in user can read the injury news');

select * from finish();
rollback;
