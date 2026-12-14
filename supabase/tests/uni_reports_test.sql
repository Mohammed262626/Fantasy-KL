-- pgTAP: report a problem (0060) — validation, the spam limit and row level
-- security on public.uni_reports.

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

-- ---- fixtures --------------------------------------------------------------
insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, aud, role) values
  ('a0000000-0000-0000-0000-0000000000a1', 'rep_a@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"rep_a","display_name":"Rep A","batch":"29"}',
   'authenticated', 'authenticated'),
  ('a0000000-0000-0000-0000-0000000000b1', 'rep_b@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"rep_b","display_name":"Rep B","batch":"29"}',
   'authenticated', 'authenticated'),
  ('a0000000-0000-0000-0000-0000000000ad', 'rep_admin@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"rep_admin","display_name":"Rep Admin","batch":"29"}',
   'authenticated', 'authenticated');

-- profiles are auto-created by the signup trigger; promote one to admin.
update app.profiles set role = 'admin'
 where id = 'a0000000-0000-0000-0000-0000000000ad';

-- ---- as manager A ----------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);

select throws_ok(
  $$ select public.uni_submit_report('x', 'abc', '1.0', 'android') $$,
  'P0001', 'message_too_short', 'validation: a too-short message is refused');

select throws_ok(
  $$ select public.uni_submit_report('x', repeat('z', 2001), '1.0', 'android') $$,
  'P0001', 'message_too_long', 'validation: an over-long message is refused');

select lives_ok(
  $$ select public.uni_submit_report('Bug', 'Something broke in the app', '2.6.2', 'android') $$,
  'submit: a manager can file a report');

-- ---- stored row (checked as the table owner) -------------------------------
reset role;
select is(
  (select count(*)::int from public.uni_reports
    where user_id = 'a0000000-0000-0000-0000-0000000000a1'),
  1, 'store: exactly one report was written');
select is(
  (select message from public.uni_reports
    where user_id = 'a0000000-0000-0000-0000-0000000000a1'),
  'Something broke in the app', 'store: the message is kept');
select is(
  (select app_version from public.uni_reports
    where user_id = 'a0000000-0000-0000-0000-0000000000a1'),
  '2.6.2', 'store: the app version is attached');
select is(
  (select email from public.uni_reports
    where user_id = 'a0000000-0000-0000-0000-0000000000a1'),
  'rep_a@kamsa.test', 'store: the reporter email is attached from the account');
select is(
  (select status from public.uni_reports
    where user_id = 'a0000000-0000-0000-0000-0000000000a1'),
  'open', 'store: a new report starts open');

-- ---- spam limit: 4th report within the hour --------------------------------
delete from public.uni_reports where user_id = 'a0000000-0000-0000-0000-0000000000a1';
insert into public.uni_reports (user_id, message, created_at) values
  ('a0000000-0000-0000-0000-0000000000a1', 'old 1', now() - interval '5 minutes'),
  ('a0000000-0000-0000-0000-0000000000a1', 'old 2', now() - interval '4 minutes'),
  ('a0000000-0000-0000-0000-0000000000a1', 'old 3', now() - interval '3 minutes');

set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
select throws_ok(
  $$ select public.uni_submit_report(null, 'One more report please', '1.0', 'android') $$,
  'P0001', 'too_many_reports', 'spam: the 4th report in an hour is refused');

-- ---- spam limit: two reports within 30 seconds -----------------------------
reset role;
delete from public.uni_reports where user_id = 'a0000000-0000-0000-0000-0000000000a1';
insert into public.uni_reports (user_id, message, created_at)
values ('a0000000-0000-0000-0000-0000000000a1', 'just now', now());

set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
select throws_ok(
  $$ select public.uni_submit_report(null, 'Another one right away', '1.0', 'android') $$,
  'P0001', 'report_too_soon', 'spam: a second report within 30 seconds is refused');

-- ---- anonymous callers -----------------------------------------------------
reset role;
select set_config('request.jwt.claims', '', true);
set local role authenticated;
select throws_ok(
  $$ select public.uni_submit_report('x', 'no session at all', '1.0', 'android') $$,
  'P0001', 'auth_required', 'security: a caller without a session is refused');

-- ---- row level security ----------------------------------------------------
reset role;
insert into public.uni_reports (user_id, message)
values ('a0000000-0000-0000-0000-0000000000a1', 'private report');

-- a plain manager cannot read the reports table at all
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
select is(
  (select count(*)::int from public.uni_reports),
  0, 'RLS: a plain manager reads no reports');

-- an admin reads everything
reset role;
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-0000000000ad","role":"authenticated"}', true);
select ok(
  (select count(*)::int from public.uni_reports) > 0,
  'RLS: an admin reads the reports');

select * from finish();
rollback;
