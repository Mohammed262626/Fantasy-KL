-- 0061 — Forgot password: an admin-issued one-time temporary password.
--
-- A manager who forgot their password messages the league admins on WhatsApp
-- (the login screen points them there). An admin generates a one-time temporary
-- password, tells the manager, and the app forces a password change at the next
-- sign-in. Admin accounts can never be reset this way, only a real admin can
-- issue a reset, and every reset and change is written to app.admin_audit.
--
-- Nothing secret ships in the app: the WhatsApp chat opens on the device.

-- ---------------------------------------------------------------------------
-- 1. Reset log — at most one pending reset per manager.
-- ---------------------------------------------------------------------------
create table if not exists public.uni_password_resets (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null,
  created_by uuid,
  created_at timestamptz not null default now(),
  used_at    timestamptz
);

create index if not exists uni_password_resets_user_idx
  on public.uni_password_resets(user_id, created_at desc);
create index if not exists uni_password_resets_pending_idx
  on public.uni_password_resets(user_id) where used_at is null;

alter table public.uni_password_resets enable row level security;

-- A manager sees their own pending reset (so the app knows to force a change);
-- an admin sees every row. No direct writes: the insert happens inside
-- uni_admin_reset_password and the used-stamp inside uni_password_reset_complete.
drop policy if exists uni_password_resets_read on public.uni_password_resets;
create policy uni_password_resets_read on public.uni_password_resets
  for select to authenticated
  using (user_id = auth.uid() or app.is_admin());

revoke all on public.uni_password_resets from anon, authenticated;
grant select on public.uni_password_resets to authenticated;

-- ---------------------------------------------------------------------------
-- 2. app.generate_temp_password() — a readable one-time password.
-- ---------------------------------------------------------------------------
create or replace function app.generate_temp_password()
returns text
language plpgsql
volatile
as $$
declare
  v_alphabet constant text :=
    'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789';
  v_bytes bytea := extensions.gen_random_bytes(10);
  v_out   text := '';
  i       int;
begin
  for i in 0..9 loop
    v_out := v_out
      || substr(v_alphabet, (get_byte(v_bytes, i) % length(v_alphabet)) + 1, 1);
  end loop;
  return v_out;
end;
$$;

-- ---------------------------------------------------------------------------
-- 3. uni_admin_reset_password — admin only, managers only.
-- ---------------------------------------------------------------------------
create or replace function public.uni_admin_reset_password(p_user_id uuid)
returns text
language plpgsql
security definer
set search_path = public, app, auth, extensions
as $$
declare
  v_role  app.user_role;
  v_email text;
  v_pw    text;
begin
  if not app.is_admin() then
    raise exception 'not_admin' using errcode = 'P0001';
  end if;
  if p_user_id is null then
    raise exception 'user_not_found' using errcode = 'P0001';
  end if;

  select p.role, u.email
    into v_role, v_email
    from app.profiles p
    join auth.users u on u.id = p.id
   where p.id = p_user_id;

  if v_role is null then
    raise exception 'user_not_found' using errcode = 'P0001';
  end if;
  if v_role = 'admin' then
    -- Admin accounts never go through this path.
    raise exception 'cannot_reset_admin' using errcode = 'P0001';
  end if;

  -- Only the newest reset stays pending.
  update public.uni_password_resets
     set used_at = now()
   where user_id = p_user_id and used_at is null;

  v_pw := app.generate_temp_password();

  update auth.users
     set encrypted_password = crypt(v_pw, gen_salt('bf', 10)),
         updated_at = now()
   where id = p_user_id;

  insert into public.uni_password_resets(user_id, created_by)
  values (p_user_id, auth.uid());

  perform app.audit('password.reset', 'user', p_user_id, null,
    jsonb_build_object('email', v_email));

  return v_pw;
end;
$$;

revoke all on function public.uni_admin_reset_password(uuid) from public;
grant execute on function public.uni_admin_reset_password(uuid)
  to authenticated;

-- ---------------------------------------------------------------------------
-- 4. uni_password_reset_complete — the manager set a new password.
-- ---------------------------------------------------------------------------
create or replace function public.uni_password_reset_complete()
returns void
language plpgsql
security definer
set search_path = public, app, auth
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'auth_required' using errcode = 'P0001';
  end if;
  update public.uni_password_resets
     set used_at = now()
   where user_id = v_uid and used_at is null;
  perform app.audit('password.changed', 'user', v_uid, null, '{}'::jsonb);
end;
$$;

revoke all on function public.uni_password_reset_complete() from public;
grant execute on function public.uni_password_reset_complete()
  to authenticated;
