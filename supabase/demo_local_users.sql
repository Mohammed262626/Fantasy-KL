-- =========================================================
-- KaMSA Fantasy — LOCAL accounts (demo data)
-- =========================================================
-- demo_seed.sql expects a profile with username 'MOMO' to already
-- exist (on the hosted project that was the owner's real account).
-- This file creates a MOMO auth user you can actually log in with,
-- and gives the auto-created demo_* users a known password too.
--
-- Logins after seeding:   momo@kamsa.test / momo1234
--                         demo_1@kamsa.test … demo_5@kamsa.test / demo1234
-- Run BEFORE and AFTER demo_seed.sql (after, to patch fresh demo users).
-- Idempotent.

-- 1. MOMO account (trigger in 0002 auto-creates the profile)
-- instance_id is mandatory: GoTrue's lookups filter on it; the all-zeros
-- value is what GoTrue itself writes for local/email users.
-- GoTrue scans every token column as a plain string — NULLs there break
-- login with "Scan error ... converting NULL to string is unsupported".
-- So: instance_id + empty-string tokens are both mandatory.
insert into auth.users
  (id, instance_id, email, encrypted_password, raw_app_meta_data, raw_user_meta_data,
   aud, role, email_confirmed_at, created_at, updated_at,
   confirmation_token, recovery_token, email_change_token_new, email_change,
   email_change_token_current, phone_change_token, phone_change, reauthentication_token)
values
  (gen_random_uuid(),
   '00000000-0000-0000-0000-000000000000',
   'momo@kamsa.test',
   extensions.crypt('momo1234', extensions.gen_salt('bf', 10)),
   '{"provider":"email","providers":["email"]}'::jsonb,
   jsonb_build_object('username', 'MOMO',
                      'display_name', 'MOMO',
                      'batch', '28'),
   'authenticated', 'authenticated', now(), now(), now(),
   '', '', '', '', '', '', '', '')
on conflict do nothing;

-- 2. known passwords for the demo managers created by demo_seed.sql
-- (demo_seed inserts them like the old hosted environment did — make sure
--  instance_id + cost-10 bcrypt are set so GoTrue actually accepts logins)
update auth.users
   set instance_id = '00000000-0000-0000-0000-000000000000',
       encrypted_password = extensions.crypt('demo1234', extensions.gen_salt('bf', 10)),
       email_confirmed_at = coalesce(email_confirmed_at, now()),
       confirmation_token = coalesce(confirmation_token, ''),
       recovery_token = coalesce(recovery_token, ''),
       email_change_token_new = coalesce(email_change_token_new, ''),
       email_change = coalesce(email_change, ''),
       email_change_token_current = coalesce(email_change_token_current, ''),
       phone_change_token = coalesce(phone_change_token, ''),
       phone_change = coalesce(phone_change, ''),
       reauthentication_token = coalesce(reauthentication_token, ''),
       updated_at = now()
 where email like 'demo_%@kamsa.test'
   and (instance_id is distinct from '00000000-0000-0000-0000-000000000000'
        or encrypted_password is null
        or encrypted_password <> extensions.crypt('demo1234', extensions.gen_salt('bf', 10)));

-- 3. repair a MOMO row that already existed before this file was added
--    (e.g. created by an older run without instance_id / token defaults)
update auth.users
   set instance_id = '00000000-0000-0000-0000-000000000000',
       encrypted_password = extensions.crypt('momo1234', extensions.gen_salt('bf', 10)),
       confirmation_token = coalesce(confirmation_token, ''),
       recovery_token = coalesce(recovery_token, ''),
       email_change_token_new = coalesce(email_change_token_new, ''),
       email_change = coalesce(email_change, ''),
       email_change_token_current = coalesce(email_change_token_current, ''),
       phone_change_token = coalesce(phone_change_token, ''),
       phone_change = coalesce(phone_change, ''),
       reauthentication_token = coalesce(reauthentication_token, ''),
       updated_at = now()
 where email = 'momo@kamsa.test'
   and (instance_id is distinct from '00000000-0000-0000-0000-000000000000'
        or confirmation_token is null
        or encrypted_password is null
        or encrypted_password <> extensions.crypt('momo1234', extensions.gen_salt('bf', 10)));
