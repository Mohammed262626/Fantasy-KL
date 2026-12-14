-- 0060 — Report a problem.
--
-- A manager files a short report from More > Report a problem. The server
-- stores it (Admin > Reports reads it back) and the app then opens a WhatsApp
-- chat with the league admins, pre-filled with the report text.
--
-- Sending happens on the device through a wa.me link, so no bot token or
-- secret key is ever shipped inside the app. This migration only adds the
-- write-side RPC, its validation and a spam limit; the table itself (with RLS)
-- was created in 0057.

-- ---------------------------------------------------------------------------
-- 1. uni_submit_report — validated insert with a rate limit
-- ---------------------------------------------------------------------------
create or replace function public.uni_submit_report(
  p_subject     text,
  p_message     text,
  p_app_version text default null,
  p_platform    text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, app, auth
as $$
declare
  v_uid     uuid := auth.uid();
  v_message text := btrim(coalesce(p_message, ''));
  v_subject text := nullif(btrim(coalesce(p_subject, '')), '');
  v_email   text;
  v_recent  int;
  v_last    timestamptz;
  v_id      uuid;
begin
  if v_uid is null then
    raise exception 'auth_required' using errcode = 'P0001';
  end if;
  if length(v_message) < 5 then
    raise exception 'message_too_short' using errcode = 'P0001';
  end if;
  if length(v_message) > 2000 then
    raise exception 'message_too_long' using errcode = 'P0001';
  end if;
  if v_subject is not null and length(v_subject) > 120 then
    raise exception 'subject_too_long' using errcode = 'P0001';
  end if;

  -- Spam limit: at most 3 reports an hour, and never two within 30 seconds.
  select count(*), max(created_at)
    into v_recent, v_last
    from public.uni_reports
   where user_id = v_uid
     and created_at > now() - interval '1 hour';

  if v_recent >= 3 then
    raise exception 'too_many_reports' using errcode = 'P0001';
  end if;
  if v_last is not null and v_last > now() - interval '30 seconds' then
    raise exception 'report_too_soon' using errcode = 'P0001';
  end if;

  -- Attached automatically so the admins can reach the reporter back.
  select email into v_email from auth.users where id = v_uid;

  insert into public.uni_reports
    (user_id, email, subject, message, app_version, platform)
  values
    (v_uid, v_email, v_subject, v_message,
     nullif(btrim(coalesce(p_app_version, '')), ''),
     nullif(btrim(coalesce(p_platform, '')), ''))
  returning id into v_id;

  return v_id;
end;
$$;

revoke all on function public.uni_submit_report(text, text, text, text) from public;
grant execute on function public.uni_submit_report(text, text, text, text)
  to authenticated;
