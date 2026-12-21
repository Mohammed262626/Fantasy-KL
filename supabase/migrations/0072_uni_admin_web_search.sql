-- =========================================================
-- 0072 — Admin web: search managers + reports by email / team
-- =========================================================
-- The standalone admin web (kamsa-admin) shows the full managers and reports
-- lists. Both now search on the server so the filter covers every row:
--   • uni_admin_managers — email (auth.users) or team name (uni_squads)
--   • uni_admin_reports  — reporter email or the reporter's team name
-- Both are admin-only (app.is_admin()).

create or replace function public.uni_admin_managers(
  p_limit  integer default 30,
  p_search text default null
)
returns table (
  id            uuid,
  username      text,
  display_name  text,
  batch         text,
  role          text,
  email         text,
  team_name     text,
  pending_reset boolean
)
language plpgsql
stable
security definer
set search_path = public, app, auth
as $$
declare
  v_limit integer := greatest(1, least(coalesce(p_limit, 30), 1000));
  v_query text := lower(btrim(coalesce(p_search, '')));
begin
  if not app.is_admin() then
    raise exception 'not_admin';
  end if;

  return query
  select
    p.id,
    p.username,
    p.display_name,
    p.batch,
    p.role::text,
    u.email::text,
    s.name,
    exists (
      select 1
      from public.uni_password_resets r
      where r.user_id = p.id and r.used_at is null
    ) as pending_reset
  from app.profiles p
  left join auth.users u on u.id = p.id
  left join public.uni_squads s on s.user_id = p.id
  where p.role = 'manager'
    and (
      v_query = ''
      or position(v_query in lower(coalesce(u.email::text, ''))) > 0
      or position(v_query in lower(coalesce(s.name, ''))) > 0
    )
  order by coalesce(nullif(btrim(p.display_name), ''), p.username), p.id
  limit v_limit;
end;
$$;

create or replace function public.uni_admin_reports(
  p_limit  integer default 500,
  p_search text default null
)
returns table (
  id          uuid,
  user_id     uuid,
  email       text,
  subject     text,
  message     text,
  app_version text,
  platform    text,
  status      text,
  admin_note  text,
  created_at  timestamptz,
  resolved_at timestamptz,
  team_name   text
)
language plpgsql
stable
security definer
set search_path = public, app, auth
as $$
declare
  v_limit integer := greatest(1, least(coalesce(p_limit, 500), 2000));
  v_query text := lower(btrim(coalesce(p_search, '')));
begin
  if not app.is_admin() then
    raise exception 'not_admin';
  end if;

  return query
  select
    r.id,
    r.user_id,
    r.email,
    r.subject,
    r.message,
    r.app_version,
    r.platform,
    r.status,
    r.admin_note,
    r.created_at,
    r.resolved_at,
    s.name as team_name
  from public.uni_reports r
  left join public.uni_squads s on s.user_id = r.user_id
  where v_query = ''
    or position(v_query in lower(coalesce(r.email, ''))) > 0
    or position(v_query in lower(coalesce(s.name, ''))) > 0
  order by r.created_at desc
  limit v_limit;
end;
$$;

revoke all on function public.uni_admin_managers(integer, text) from public;
grant execute on function public.uni_admin_managers(integer, text) to authenticated;

revoke all on function public.uni_admin_reports(integer, text) from public;
grant execute on function public.uni_admin_reports(integer, text) to authenticated;
