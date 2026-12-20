-- =========================================================
-- 0071 — Admin > Reports > Managers: email + team name + search
-- =========================================================
-- The managers list used to read app.profiles directly, which has no email
-- (it lives in auth.users) and no team name (it lives in uni_squads). The
-- admin search box filters by either, across all managers — not just the
-- loaded page.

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
  v_limit integer := greatest(1, least(coalesce(p_limit, 30), 200));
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

revoke all on function public.uni_admin_managers(integer, text) from public;
grant execute on function public.uni_admin_managers(integer, text) to authenticated;
