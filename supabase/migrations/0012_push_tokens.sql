-- 0012 — push notification device tokens
--
-- One row per installed device. The app registers its FCM token after login
-- and removes it on logout; the `push-send` edge function reads these rows
-- with the service role.
--
-- PostgREST only exposes `public`, so the client never touches the table
-- directly: it goes through the two security-definer wrappers below.

create table if not exists app.device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  token text not null unique,
  platform text not null default 'android',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists device_tokens_user_idx on app.device_tokens (user_id);

alter table app.device_tokens enable row level security;

drop policy if exists device_tokens_own on app.device_tokens;
create policy device_tokens_own on app.device_tokens
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

grant select, insert, update, delete on app.device_tokens to authenticated;
grant all on app.device_tokens to service_role;

-- ---------- registration ----------

create or replace function app.register_device_token(p_token text, p_platform text default 'android')
returns void
language plpgsql
security definer
set search_path = app, public
as $function$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if p_token is null or length(trim(p_token)) < 20 then
    raise exception 'invalid_token';
  end if;

  insert into app.device_tokens (user_id, token, platform)
  values (v_uid, trim(p_token), coalesce(nullif(p_platform, ''), 'android'))
  on conflict (token) do update set
    user_id = excluded.user_id,
    platform = excluded.platform,
    updated_at = now();
end;
$function$;

create or replace function app.unregister_device_token(p_token text)
returns void
language plpgsql
security definer
set search_path = app, public
as $function$
begin
  -- a token may only be removed by its owner
  delete from app.device_tokens
  where token = trim(p_token) and user_id = auth.uid();
end;
$function$;

-- remove every device of the current user (logout)
create or replace function app.unregister_my_devices()
returns void
language plpgsql
security definer
set search_path = app, public
as $function$
begin
  delete from app.device_tokens where user_id = auth.uid();
end;
$function$;

-- ---------- public wrappers ----------

create or replace function public.register_device_token(p_token text, p_platform text default 'android')
returns void
language sql
security definer
set search_path = app, public
as $function$
  select app.register_device_token(p_token, p_platform);
$function$;

create or replace function public.unregister_device_token(p_token text)
returns void
language sql
security definer
set search_path = app, public
as $function$
  select app.unregister_device_token(p_token);
$function$;

create or replace function public.unregister_my_devices()
returns void
language sql
security definer
set search_path = app, public
as $function$
  select app.unregister_my_devices();
$function$;

grant execute on function
  public.register_device_token(text, text),
  public.unregister_device_token(text),
  public.unregister_my_devices()
to authenticated;

notify pgrst, 'reload schema';