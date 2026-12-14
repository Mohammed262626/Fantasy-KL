-- pgTAP: forgot password (0061) — an admin-only one-time temporary password.
-- The manager must change it at the next sign-in; admin accounts and plain
-- managers can never be reset, and every reset/change is audited.

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

-- ---- fixtures --------------------------------------------------------------
insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, aud, role) values
  ('b0000000-0000-0000-0000-0000000000a1', 'pw_m1@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"pw_m1","display_name":"PW M1","batch":"29"}',
   'authenticated', 'authenticated'),
  ('b0000000-0000-0000-0000-0000000000b1', 'pw_m2@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"pw_m2","display_name":"PW M2","batch":"29"}',
   'authenticated', 'authenticated'),
  ('b0000000-0000-0000-0000-0000000000ad', 'pw_adm@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"pw_adm","display_name":"PW Admin","batch":"29"}',
   'authenticated', 'authenticated');

-- profiles are auto-created by the signup trigger; promote one to admin.
update app.profiles set role = 'admin'
 where id = 'b0000000-0000-0000-0000-0000000000ad';

-- ---- permissions -----------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"b0000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
select throws_ok(
  $$ select public.uni_admin_reset_password('b0000000-0000-0000-0000-0000000000b1') $$,
  'P0001', 'not_admin', 'security: a plain manager cannot reset a password');

reset role;
select set_config('request.jwt.claims', '', true);
set local role authenticated;
select throws_ok(
  $$ select public.uni_admin_reset_password('b0000000-0000-0000-0000-0000000000b1') $$,
  'P0001', 'not_admin', 'security: an anonymous caller cannot reset a password');

reset role;
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"b0000000-0000-0000-0000-0000000000ad","role":"authenticated"}', true);
select throws_ok(
  $$ select public.uni_admin_reset_password('b0000000-0000-0000-0000-0000000000ad') $$,
  'P0001', 'cannot_reset_admin',
  'security: an admin account cannot be reset this way');
select throws_ok(
  $$ select public.uni_admin_reset_password('00000000-0000-0000-0000-000000000000') $$,
  'P0001', 'user_not_found', 'validation: an unknown user is refused');

-- ---- the admin issues a reset for a manager --------------------------------
with r as (select public.uni_admin_reset_password(
  'b0000000-0000-0000-0000-0000000000a1') as v)
select set_config('kamsa.pw1', v, true) from r;

reset role;
select ok(length(current_setting('kamsa.pw1')) >= 8,
  'reset: a temporary password is issued');
select ok(
  (select encrypted_password =
          crypt(current_setting('kamsa.pw1'), encrypted_password)
     from auth.users where id = 'b0000000-0000-0000-0000-0000000000a1'),
  'reset: the temp password verifies against the stored hash');
select is(
  (select count(*)::int from public.uni_password_resets
    where user_id = 'b0000000-0000-0000-0000-0000000000a1' and used_at is null),
  1, 'reset: one pending reset is recorded');
select ok(
  (select count(*) from app.admin_audit
    where action = 'password.reset'
      and entity_id = 'b0000000-0000-0000-0000-0000000000a1') > 0,
  'audit: the reset is logged');

-- a second reset invalidates the first, so only the newest stays pending
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"b0000000-0000-0000-0000-0000000000ad","role":"authenticated"}', true);
with r as (select public.uni_admin_reset_password(
  'b0000000-0000-0000-0000-0000000000a1') as v)
select set_config('kamsa.pw2', v, true) from r;

reset role;
select is(
  (select count(*)::int from public.uni_password_resets
    where user_id = 'b0000000-0000-0000-0000-0000000000a1' and used_at is null),
  1, 'reset: only the newest reset stays pending');
select ok(current_setting('kamsa.pw2') <> current_setting('kamsa.pw1'),
  'reset: each issue is a fresh password');

-- ---- row level security ----------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"b0000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
select is(
  (select count(*)::int from public.uni_password_resets),
  2, 'RLS: a manager sees only their own reset rows');
select is(
  (select count(*)::int from public.uni_password_resets where used_at is null),
  1, 'RLS: only the newest of the manager''s resets is still pending');

reset role;
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"b0000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
select is(
  (select count(*)::int from public.uni_password_resets),
  0, 'RLS: another manager sees no resets');

reset role;
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"b0000000-0000-0000-0000-0000000000ad","role":"authenticated"}', true);
select ok(
  (select count(*)::int from public.uni_password_resets) >= 1,
  'RLS: an admin sees the resets');

-- ---- completing the reset --------------------------------------------------
reset role;
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"b0000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
select lives_ok(
  $$ select public.uni_password_reset_complete() $$,
  'complete: the manager can finish the reset');

reset role;
select is(
  (select count(*)::int from public.uni_password_resets
    where user_id = 'b0000000-0000-0000-0000-0000000000a1' and used_at is null),
  0, 'complete: the pending reset is cleared');
select ok(
  (select count(*) from app.admin_audit
    where action = 'password.changed'
      and entity_id = 'b0000000-0000-0000-0000-0000000000a1') > 0,
  'audit: the change is logged');

set local role authenticated;
select set_config('request.jwt.claims', '', true);
select throws_ok(
  $$ select public.uni_password_reset_complete() $$,
  'P0001', 'auth_required',
  'security: an anonymous caller cannot complete a reset');

-- ---- no direct writes through the REST surface -----------------------------
reset role;
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"b0000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
select throws_ok(
  $$ insert into public.uni_password_resets(user_id)
       values ('b0000000-0000-0000-0000-0000000000a1') $$,
  '42501', null, 'RLS: a manager cannot write the reset log directly');

select * from finish();
rollback;
