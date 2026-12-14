-- pgTAP: university notifications (0059) — generators, de-duplication, the
-- per-type preferences RPC and row level security.

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

-- ---- fixtures --------------------------------------------------------------
insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, aud, role) values
  ('f0000000-0000-0000-0000-000000000001', 'notif_a@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"notif_a","display_name":"Notif A","batch":"29"}',
   'authenticated', 'authenticated'),
  ('f0000000-0000-0000-0000-000000000002', 'notif_b@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"notif_b","display_name":"Notif B","batch":"29"}',
   'authenticated', 'authenticated');

insert into public.uni_clubs (id, name, short_name) values
  ('c1000000-0000-0000-0000-00000000000a'::uuid, 'Notif FC', 'NFC');

insert into public.uni_players (id, club_id, name, position, price) values
  ('a1000000-0000-0000-0000-000000000001'::uuid,
   'c1000000-0000-0000-0000-00000000000a'::uuid, 'Notif One', 'MID', 5.0),
  ('a1000000-0000-0000-0000-000000000002'::uuid,
   'c1000000-0000-0000-0000-00000000000a'::uuid, 'Notif Two', 'MID', 5.0);

insert into public.uni_gameweeks (id, number, deadline) values
  ('91000000-0000-0000-0000-000000000901', 9201, now() + interval '1 day');

insert into public.uni_squads (id, user_id, name) values
  ('d1000000-0000-0000-0000-00000000000a',
   'f0000000-0000-0000-0000-000000000001', 'Notif A FC'),
  ('d1000000-0000-0000-0000-00000000000b',
   'f0000000-0000-0000-0000-000000000002', 'Notif B FC');

insert into public.uni_squad_picks
  (gameweek_id, squad_id, player_id, is_starter, purchase_price)
values
  ('91000000-0000-0000-0000-000000000901',
   'd1000000-0000-0000-0000-00000000000a',
   'a1000000-0000-0000-0000-000000000001', true, 5.0),
  ('91000000-0000-0000-0000-000000000901',
   'd1000000-0000-0000-0000-00000000000b',
   'a1000000-0000-0000-0000-000000000002', true, 5.0);

insert into public.uni_fixtures (id, gameweek_id, home_club_id, away_club_id, kickoff_at)
values ('f1000000-0000-0000-0000-000000000001',
        '91000000-0000-0000-0000-000000000901',
        'c1000000-0000-0000-0000-00000000000a',
        'c1000000-0000-0000-0000-00000000000a', now());

-- ---- generator: news -------------------------------------------------------
insert into public.uni_posts (id, title, body) values
  ('00100000-0000-0000-0000-000000000001', 'Big news', 'The league is back');

select is((select count(*)::int from public.uni_notifications
           where user_id = 'f0000000-0000-0000-0000-000000000001'
             and dedupe_key = 'post:00100000-0000-0000-0000-000000000001'),
  1, 'news: manager A receives the post');
select is((select body from public.uni_notifications
           where user_id = 'f0000000-0000-0000-0000-000000000001'
             and dedupe_key = 'post:00100000-0000-0000-0000-000000000001'),
  'The league is back', 'news: body is copied');

-- ---- de-duplication --------------------------------------------------------
select app.uni_notify('f0000000-0000-0000-0000-000000000001', 'message', 'Twice', 'x', '/', 'dupe:1');
select app.uni_notify('f0000000-0000-0000-0000-000000000001', 'message', 'Twice', 'x', '/', 'dupe:1');
select is((select count(*)::int from public.uni_notifications
           where user_id = 'f0000000-0000-0000-0000-000000000001'
             and dedupe_key = 'dupe:1'),
  1, 'dedupe: the same key inserts only once');

-- ---- generator: goal -------------------------------------------------------
insert into public.uni_match_events
  (id, fixture_id, kind, club_id, player_id, period, clock)
values
  ('e1000000-0000-0000-0000-000000000001',
   'f1000000-0000-0000-0000-000000000001', 'goal',
   'c1000000-0000-0000-0000-00000000000a',
   'a1000000-0000-0000-0000-000000000001', 1, 10);

select is((select count(*)::int from public.uni_notifications
           where user_id = 'f0000000-0000-0000-0000-000000000001' and kind = 'goal'),
  1, 'goal: the owning manager is notified');
select is((select count(*)::int from public.uni_notifications
           where user_id = 'f0000000-0000-0000-0000-000000000002' and kind = 'goal'),
  0, 'goal: a manager who does not own the player is not');

-- ---- generator: red card ---------------------------------------------------
insert into public.uni_match_events
  (id, fixture_id, kind, club_id, player_id, period, clock)
values
  ('e1000000-0000-0000-0000-000000000002',
   'f1000000-0000-0000-0000-000000000001', 'red',
   'c1000000-0000-0000-0000-00000000000a',
   'a1000000-0000-0000-0000-000000000002', 1, 20);

select is((select count(*)::int from public.uni_notifications
           where user_id = 'f0000000-0000-0000-0000-000000000002' and kind = 'red_card'),
  1, 'red card: the owning manager is notified');

-- ---- undo: deleting the event withdraws the message ------------------------
delete from public.uni_match_events where id = 'e1000000-0000-0000-0000-000000000001';
select is((select count(*)::int from public.uni_notifications
           where dedupe_key = 'event:e1000000-0000-0000-0000-000000000001'),
  0, 'undo: removing an event deletes its notification');

-- ---- generator: results ----------------------------------------------------
insert into public.uni_squad_results (gameweek_id, squad_id, total_points) values
  ('91000000-0000-0000-0000-000000000901', 'd1000000-0000-0000-0000-00000000000a', 61),
  ('91000000-0000-0000-0000-000000000901', 'd1000000-0000-0000-0000-00000000000b', 40);

update public.uni_gameweeks set is_finished = true
where id = '91000000-0000-0000-0000-000000000901';

select is((select count(*)::int from public.uni_notifications
           where user_id = 'f0000000-0000-0000-0000-000000000001' and kind = 'result'),
  1, 'result: a manager is told when the gameweek closes');
select is((select body from public.uni_notifications
           where user_id = 'f0000000-0000-0000-0000-000000000001' and kind = 'result'),
  'Your team scored 61 points.', 'result: carries the manager''s own points');

-- ---- RLS + RPCs as manager A ----------------------------------------------
reset role;
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"f0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);

select ok((select count(*)::int from public.uni_notifications) > 0,
  'RLS: a manager sees their own rows');
select is((select count(*)::int from public.uni_notifications
           where user_id = 'f0000000-0000-0000-0000-000000000002'),
  0, 'RLS: a manager cannot read another manager''s rows');

-- mark all read only touches the caller
select public.uni_mark_all_notifications_read();
select is((select count(*)::int from public.uni_notifications where read_at is null),
  0, 'mark-all-read: the caller''s inbox is cleared');
reset role;
select ok((select count(*)::int from public.uni_notifications
           where user_id = 'f0000000-0000-0000-0000-000000000002' and read_at is null) > 0,
  'mark-all-read: another manager''s inbox is untouched');

-- ---- preferences -----------------------------------------------------------
set local role authenticated;
select is((public.uni_set_notification_pref('goal', false)).goal, false,
  'pref: turning goals off is persisted');
select is((public.uni_set_notification_pref('result', true)).result, true,
  'pref: results default on and can be set back');

select throws_ok(
  $$ select public.uni_set_notification_pref('bogus', true) $$,
  'P0001', 'bad_kind', 'pref: an unknown kind is rejected');

-- ---- broadcast is admin-only ----------------------------------------------
select throws_ok(
  $$ select public.uni_admin_broadcast('Hello') $$,
  'P0001', 'admin_only', 'broadcast: a plain manager is refused');

select is((select count(*)::int from public.uni_notification_prefs
           where user_id = 'f0000000-0000-0000-0000-000000000002'),
  0, 'RLS: prefs are private to the caller');

select * from finish();
rollback;
