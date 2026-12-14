-- 0065 — "update available" notifications.
--
-- A new notification kind, `update`, tells managers that a newer build of the
-- app exists. The admin fires it once per version through
-- public.uni_admin_announce_update(); the fan-out is idempotent per version
-- thanks to the (user_id, dedupe_key) index, and delivery rides the existing
-- push-send `uni-notify-scan` — so it lands in the inbox and honours the
-- per-type switch.
--
-- Depends on 0059 (notifications + preferences) and 0064 (kind/pref pattern).

-- ---------------------------------------------------------------------------
-- 1. a new notification kind
-- ---------------------------------------------------------------------------
alter table public.uni_notifications
  drop constraint if exists uni_notifications_kind_check;
alter table public.uni_notifications
  add constraint uni_notifications_kind_check
  check (kind in ('news', 'message', 'goal', 'red_card', 'result',
                  'price_change', 'update'));

-- ---------------------------------------------------------------------------
-- 2. a per-type switch for it
-- ---------------------------------------------------------------------------
alter table public.uni_notification_prefs
  add column if not exists update boolean not null default true;

-- Same setter as 0059/0064, one extra name in the whitelist.
create or replace function public.uni_set_notification_pref(
  p_kind    text,
  p_enabled boolean
) returns public.uni_notification_prefs
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_uid uuid := auth.uid();
  v_row public.uni_notification_prefs;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if p_kind not in ('news', 'message', 'goal', 'red_card', 'result',
                    'price_change', 'update') then
    raise exception 'bad_kind';
  end if;

  insert into public.uni_notification_prefs (user_id) values (v_uid)
    on conflict (user_id) do nothing;

  execute format(
    'update public.uni_notification_prefs set %I = $1, updated_at = now() where user_id = $2',
    p_kind
  ) using coalesce(p_enabled, true), v_uid;

  select * into v_row from public.uni_notification_prefs where user_id = v_uid;
  return v_row;
end;
$$;

-- ---------------------------------------------------------------------------
-- 3. announce a new app version (admin only)
-- ---------------------------------------------------------------------------
-- p_version is the release tag/version (e.g. "2.6.3"). Every squad owner gets
-- one `update` notification for that version; a repeat call is a no-op.
-- Returns how many inbox rows were created.
create or replace function public.uni_admin_announce_update(
  p_version text,
  p_note    text default null
) returns integer
language plpgsql
security definer
set search_path = public, app
as $$
declare
  v_version text := btrim(coalesce(p_version, ''));
  v_before  integer;
  v_after   integer;
begin
  if not app.is_admin() then
    raise exception 'admin_only';
  end if;
  if v_version = '' then
    raise exception 'version_required';
  end if;

  select count(*) into v_before from public.uni_notifications;

  perform app.uni_notify_managers(
    'update',
    'Update ' || v_version || ' available',
    coalesce(nullif(btrim(coalesce(p_note, '')), ''),
             'A new version of KaMSA Fantasy is ready. Tap to update.'),
    '/update',
    'update:' || v_version
  );

  select count(*) into v_after from public.uni_notifications;
  return v_after - v_before;
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. grants
-- ---------------------------------------------------------------------------
revoke all on function public.uni_admin_announce_update(text, text) from public;
grant execute on function public.uni_admin_announce_update(text, text) to authenticated;
