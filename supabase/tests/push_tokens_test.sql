-- pgTAP: push device tokens (table shape, RLS, registration RPCs).
--
-- The app only ever talks to the public wrappers, so those are what we test:
-- a manager registers their own device, cannot see another manager's rows,
-- and logout clears only their own tokens.

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, aud, role) values
  ('e0000000-0000-0000-0000-000000000001', 'push_a@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"push_a","display_name":"Push A","batch":"29"}',
   'authenticated', 'authenticated'),
  ('e0000000-0000-0000-0000-000000000002', 'push_b@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"push_b","display_name":"Push B","batch":"30"}',
   'authenticated', 'authenticated');

-- ---------------------------------------------------------------------------
-- shape
-- ---------------------------------------------------------------------------
select has_table('app', 'device_tokens', 'device_tokens table exists');
select col_is_pk('app', 'device_tokens', 'id', 'id is the primary key');
select col_is_unique('app', 'device_tokens', 'token', 'a device token is unique');
select has_index('app', 'device_tokens', 'device_tokens_user_idx', 'user index exists');

select has_function('public', 'register_device_token', array['text', 'text'],
  'public.register_device_token exists');
select has_function('public', 'unregister_device_token', array['text'],
  'public.unregister_device_token exists');
select has_function('public', 'unregister_my_devices', array[]::text[],
  'public.unregister_my_devices exists');

select is((select relrowsecurity from pg_class where oid = 'app.device_tokens'::regclass),
  true, 'RLS is enabled on device_tokens');

-- ---------------------------------------------------------------------------
-- manager A registers
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"e0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
set local role authenticated;

select lives_ok(
  $$select public.register_device_token('a-device-token-0000000000001', 'android')$$,
  'manager A registers a device');

select is((select count(*) from app.device_tokens),
  1::bigint, 'A sees exactly one row');

select is((select user_id from app.device_tokens limit 1),
  'e0000000-0000-0000-0000-000000000001'::uuid, 'the row belongs to A');

-- re-registering the same token is idempotent, not a duplicate
select lives_ok(
  $$select public.register_device_token('a-device-token-0000000000001', 'android')$$,
  're-registering the same token is allowed');

select is((select count(*) from app.device_tokens),
  1::bigint, 'still one row after re-register');

select throws_ok(
  $$select public.register_device_token('short', 'android')$$,
  'invalid_token', 'a too-short token is rejected');

-- ---------------------------------------------------------------------------
-- manager B: cannot read A's devices
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"e0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);

select is((select count(*) from app.device_tokens),
  0::bigint, 'B cannot see A tokens through RLS');

select lives_ok(
  $$select public.register_device_token('b-device-token-0000000000002', 'android')$$,
  'manager B registers their own device');

select is((select count(*) from app.device_tokens),
  1::bigint, 'B sees only their own row');

-- B cannot delete A's token by guessing it
select lives_ok(
  $$select public.unregister_device_token('a-device-token-0000000000001')$$,
  'unregister of a foreign token does not error');

select is((select count(*) from app.device_tokens),
  1::bigint, 'B still sees their own row only');

select set_config('request.jwt.claims',
  '{"sub":"e0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);

select is((select count(*) from app.device_tokens),
  1::bigint, 'A token survived B''s attempted delete');

-- ---------------------------------------------------------------------------
-- logout clears only my devices
-- ---------------------------------------------------------------------------
select lives_ok(
  $$select public.unregister_my_devices()$$,
  'A clears their devices on logout');

select is((select count(*) from app.device_tokens),
  0::bigint, 'A has no devices left');

select is((select count(*) from app.device_tokens
           where user_id = 'e0000000-0000-0000-0000-000000000002'),
  0::bigint, 'B''s row is not visible and was not touched by A');

-- ---------------------------------------------------------------------------
-- anonymous callers are refused
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"role":"anon"}', true);
set local role anon;

select throws_ok(
  $$select public.register_device_token('anon-device-token-00000000003', 'android')$$,
  'not_authenticated', 'anonymous registration is refused');

select * from finish();

rollback;