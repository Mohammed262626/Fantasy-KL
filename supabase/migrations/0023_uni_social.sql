-- =========================================================
-- 0023 — University app: leagues, standings, feed, admin flag
-- =========================================================
-- Additive social layer for step 5:
--   uni_posts                 admin feed (read-only for managers)
--   uni_create_league         league + owner membership atomically
--   uni_join_league           join by code
--   uni_league_standings      rank / GW points / total points
--   uni_is_admin              bridge to the existing app.is_admin()

create table if not exists public.uni_posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid references auth.users(id) on delete set null,
  title text,
  body text not null,
  image_url text,
  is_pinned boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists uni_posts_created_idx
  on public.uni_posts(created_at desc);

alter table public.uni_posts enable row level security;

create policy uni_posts_read on public.uni_posts
  for select to authenticated using (true);
create policy uni_posts_admin on public.uni_posts
  for all to authenticated
  using (app.is_admin()) with check (app.is_admin());

grant select, insert, update, delete on public.uni_posts to authenticated;

-- ---------------------------------------------------------------------------
-- admin flag (same source as the released app)
-- ---------------------------------------------------------------------------
create or replace function public.uni_is_admin()
returns boolean
language sql
stable
security definer
set search_path = app, public
as $$
  select app.is_admin();
$$;

-- ---------------------------------------------------------------------------
-- league creation / join
-- ---------------------------------------------------------------------------
create or replace function public.uni_create_league(
  p_name text,
  p_code text,
  p_private boolean default true
) returns uuid
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_uid uuid := auth.uid();
  v_squad uuid;
  v_league uuid;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select id into v_squad from public.uni_squads where user_id = v_uid;
  if v_squad is null then raise exception 'no_squad'; end if;
  if btrim(coalesce(p_name, '')) = '' then raise exception 'league_name_required'; end if;
  if btrim(coalesce(p_code, '')) = '' then raise exception 'league_code_required'; end if;

  insert into public.uni_leagues (name, code, is_private, owner_id)
  values (btrim(p_name), upper(btrim(p_code)), coalesce(p_private, true), v_uid)
  returning id into v_league;

  insert into public.uni_league_members (league_id, squad_id)
  values (v_league, v_squad)
  on conflict do nothing;

  return v_league;
exception
  when unique_violation then
    raise exception 'league_code_taken';
end;
$$;

create or replace function public.uni_join_league(p_code text)
returns uuid
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_uid uuid := auth.uid();
  v_squad uuid;
  v_league uuid;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select id into v_squad from public.uni_squads where user_id = v_uid;
  if v_squad is null then raise exception 'no_squad'; end if;

  select id into v_league from public.uni_leagues
  where code = upper(btrim(coalesce(p_code, '')));
  if v_league is null then raise exception 'league_not_found'; end if;

  insert into public.uni_league_members (league_id, squad_id)
  values (v_league, v_squad)
  on conflict do nothing;

  return v_league;
end;
$$;

-- ---------------------------------------------------------------------------
-- standings
-- ---------------------------------------------------------------------------
-- Until step 6 stores per-GW results, points are computed from the member's
-- current squad and the finished gameweeks (captain currently doubled).
create or replace function public.uni_league_standings(p_league uuid)
returns table (
  rank int,
  squad_id uuid,
  team_name text,
  gw_points int,
  total_points int
)
language sql
stable
security definer
set search_path = public, auth
as $$
  with members as (
    select m.squad_id, s.name
    from public.uni_league_members m
    join public.uni_squads s on s.id = m.squad_id
    where m.league_id = p_league
  ),
  finished as (
    select id, number from public.uni_gameweeks where is_finished
  ),
  latest as (
    select id from finished order by number desc limit 1
  ),
  current_points as (
    select m.squad_id,
           coalesce(sum(
             case when sp.is_starter
               then st.points * (case when sp.is_captain then 2 else 1 end)
               else 0 end), 0)::int as pts
    from members m
    join public.uni_squad_players sp on sp.squad_id = m.squad_id
    join public.uni_player_stats st on st.player_id = sp.player_id
    join latest l on l.id = st.gameweek_id
    group by m.squad_id
  ),
  total as (
    select m.squad_id,
           coalesce(sum(
             case when sp.is_starter
               then st.points * (case when sp.is_captain then 2 else 1 end)
               else 0 end), 0)::int as pts
    from members m
    join public.uni_squad_players sp on sp.squad_id = m.squad_id
    join public.uni_player_stats st on st.player_id = sp.player_id
    join finished f on f.id = st.gameweek_id
    group by m.squad_id
  )
  select
    (row_number() over (
      order by coalesce(t.pts, 0) desc, coalesce(c.pts, 0) desc, m.name
    ))::int as rank,
    m.squad_id,
    m.name,
    coalesce(c.pts, 0)::int as gw_points,
    coalesce(t.pts, 0)::int as total_points
  from members m
  left join current_points c on c.squad_id = m.squad_id
  left join total t on t.squad_id = m.squad_id
  order by rank;
$$;

revoke all on function public.uni_is_admin() from public;
revoke all on function public.uni_create_league(text, text, boolean) from public;
revoke all on function public.uni_join_league(text) from public;
revoke all on function public.uni_league_standings(uuid) from public;

grant execute on function public.uni_is_admin() to authenticated;
grant execute on function public.uni_create_league(text, text, boolean) to authenticated;
grant execute on function public.uni_join_league(text) to authenticated;
grant execute on function public.uni_league_standings(uuid) to authenticated;

-- welcome post
insert into public.uni_posts (title, body, is_pinned)
select 'Welcome to the University League',
       'Pick your 15, set your captain, and follow every gameweek here. '
       'Fixtures, standings and admin news land on this feed.',
       true
where not exists (select 1 from public.uni_posts);