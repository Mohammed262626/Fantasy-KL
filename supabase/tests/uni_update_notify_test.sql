-- pgTAP: "update available" notifications (0065) — admin-only, one inbox row
-- per manager per version, idempotent, and a mute switch for the new kind.

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

-- ---- fixtures --------------------------------------------------------------
insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, aud, role) values
  ('e5000000-0000-0000-0000-0000000000a1', 'up_admin@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"up_admin","display_name":"Update Admin","batch":"29"}',
   'authenticated', 'authenticated'),
  ('e5000000-0000-0000-0000-0000000000b1', 'up_m1@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"up_m1","display_name":"Update M1","batch":"29"}',
   'authenticated', 'authenticated'),
  ('e5000000-0000-0000-0000-0000000000b2', 'up_m2@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"up_m2","display_name":"Update M2","batch":"29"}',
   'authenticated', 'authenticated');

insert into public.uni_squads (id, user_id, name) values
  ('e5000000-0000-0000-0000-0000000000d1',
   'e5000000-0000-0000-0000-0000000000b1', 'Update M1 FC'),
  ('e5000000-0000-0000-0000-0000000000d2',
   'e5000000-0000-0000-0000-0000000000b2', 'Update M2 FC');

update app.profiles set role = 'admin'
 where id = 'e5000000-0000-0000-0000-0000000000a1';

-- ---- a plain manager is refused -------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"e5000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
select throws_ok(
  $$ select public.uni_admin_announce_update('2.6.3') $$,
  'P0001', 'admin_only', 'update: a plain manager cannot announce');

-- ---- the admin guards the version ------------------------------------------
reset role;
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"e5000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
select throws_ok(
  $$ select public.uni_admin_announce_update('   ') $$,
  'P0001', 'version_required', 'update: a blank version is rejected');

-- ---- announcing a version reaches every manager ----------------------------
create temp table _up as
  select public.uni_admin_announce_update('2.6.3') as created;

select is((select created from _up), 2,
  'update: one inbox row per squad owner');

reset role;
select is((select count(*)::int from public.uni_notifications
           where user_id = 'e5000000-0000-0000-0000-0000000000b1'
             and kind = 'update'),
  1, 'update: manager 1 is told exactly once');
select is((select title from public.uni_notifications
           where user_id = 'e5000000-0000-0000-0000-0000000000b1'
             and kind = 'update'),
  'Update 2.6.3 available', 'update: the title carries the version');
select is((select body from public.uni_notifications
           where user_id = 'e5000000-0000-0000-0000-0000000000b1'
             and kind = 'update'),
  'A new version of KaMSA Fantasy is ready. Tap to update.',
  'update: a default body is used when none is given');
select is((select route from public.uni_notifications
           where user_id = 'e5000000-0000-0000-0000-0000000000b1'
             and kind = 'update'),
  '/update', 'update: it deep-links to the updater');
select is((select count(*)::int from public.uni_notifications
           where user_id = 'e5000000-0000-0000-0000-0000000000b2'
             and kind = 'update'),
  1, 'update: manager 2 is told too');

-- ---- a repeat call for the same version is a no-op -------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"e5000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
select is(public.uni_admin_announce_update('2.6.3'), 0,
  'update: re-announcing the same version inserts nothing');

-- ---- a custom note is kept verbatim ----------------------------------------
select is(public.uni_admin_announce_update('2.6.4', 'Faster squads!'), 2,
  'update: a new version fans out again');
reset role;
select is((select body from public.uni_notifications
           where user_id = 'e5000000-0000-0000-0000-0000000000b1'
             and dedupe_key = 'update:2.6.4'),
  'Faster squads!', 'update: a custom note is preserved');

-- ---- preferences cover the new kind ----------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"e5000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
select is((public.uni_set_notification_pref('update', false)).update,
  false, 'pref: app updates can be muted');
select throws_ok(
  $$ select public.uni_set_notification_pref('bogus', true) $$,
  'P0001', 'bad_kind', 'pref: an unknown kind is still rejected');

select * from finish();
rollback;
