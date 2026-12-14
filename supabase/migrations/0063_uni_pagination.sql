-- 0063 — Pagination for the public read RPCs.
--
-- The list-shaped read models either returned their whole result or a fixed
-- top N. As the league grows that ships more rows than one screen needs. Each
-- gains a p_offset next to its p_limit, so a caller can page through with a
-- windowed request. Every default keeps an existing call working unchanged:
-- omitting p_offset means "from the top".
--
-- Apply after 0062 (the cached wrappers for squad values / best leagues live
-- there and are re-created here with the offset added).

-- ---------------------------------------------------------------------------
-- 1. Plain list RPCs.
-- ---------------------------------------------------------------------------

-- ---- uni_injury_news -------------------------------------------------------
drop function if exists public.uni_injury_news(int);
create or replace function public.uni_injury_news(
  p_limit int default 10, p_offset int default 0)
returns table(
  player_id uuid,
  player_name text,
  pos text,
  club_id uuid,
  club_short text,
  status text,
  news text,
  status_note text,
  return_gameweek int
)
language sql
stable
security definer
set search_path = public, auth
as $$
  select p.id, p.name, p.position, p.club_id, c.short_name,
         p.status, p.news, p.status_note, p.return_gameweek
  from public.uni_players p
  join public.uni_clubs c on c.id = p.club_id
  where p.is_active
    and (p.status <> 'available'
         or (p.news is not null and btrim(p.news) <> '')
         or (p.status_note is not null and btrim(p.status_note) <> ''))
  order by public.uni_player_status_rank(p.status), p.name
  limit greatest(coalesce(p_limit, 10), 0)
  offset greatest(coalesce(p_offset, 0), 0);
$$;
grant execute on function public.uni_injury_news(int, int)
  to anon, authenticated, service_role;

-- ---- uni_new_players -------------------------------------------------------
drop function if exists public.uni_new_players(int);
create or replace function public.uni_new_players(
  p_limit int default 8, p_offset int default 0)
returns table(
  player_id uuid,
  player_name text,
  pos text,
  club_id uuid,
  club_short text,
  price numeric
)
language sql
stable
security definer
set search_path = public, auth
as $$
  select p.id, p.name, p.position, p.club_id, c.short_name, p.price
  from public.uni_players p
  join public.uni_clubs c on c.id = p.club_id
  where p.is_active
  order by p.created_at desc, p.name
  limit greatest(coalesce(p_limit, 8), 0)
  offset greatest(coalesce(p_offset, 0), 0);
$$;
grant execute on function public.uni_new_players(int, int)
  to anon, authenticated, service_role;

-- ---- uni_top_player_by_gameweek -------------------------------------------
drop function if exists public.uni_top_player_by_gameweek(int);
create or replace function public.uni_top_player_by_gameweek(
  p_limit int default 6, p_offset int default 0)
returns table(
  number int,
  player_id uuid,
  player_name text,
  pos text,
  club_id uuid,
  club_short text,
  points int
)
language sql
stable
security definer
set search_path = public, auth
as $$
  with gws as (
    select id, number from public.uni_gameweeks
    where is_finished
    order by number desc
    limit greatest(coalesce(p_limit, 6), 0)
    offset greatest(coalesce(p_offset, 0), 0)
  ),
  scored as (
    select g.number, p.id, p.name, p.position, p.club_id, c.short_name,
           st.points,
           row_number() over (partition by g.id order by st.points desc, p.name) as rn
    from gws g
    join public.uni_player_stats st on st.gameweek_id = g.id
    join public.uni_players p on p.id = st.player_id
    join public.uni_clubs c on c.id = p.club_id
  )
  select number, id, name, position, club_id, short_name, points
  from scored where rn = 1
  order by number;
$$;
grant execute on function public.uni_top_player_by_gameweek(int, int)
  to anon, authenticated, service_role;

-- ---- uni_gw_transfer_trends -----------------------------------------------
drop function if exists public.uni_gw_transfer_trends(uuid, text, int);
create or replace function public.uni_gw_transfer_trends(
  p_gw uuid,
  p_direction text,
  p_limit int default 5,
  p_offset int default 0
)
returns table(
  player_id uuid,
  player_name text,
  pos text,
  club_id uuid,
  club_short text,
  price numeric,
  cnt bigint
)
language sql
stable
security definer
set search_path = public, auth
as $$
  select p.id, p.name, p.position, p.club_id, c.short_name, p.price,
         count(*)::bigint as cnt
  from public.uni_transfers t
  join public.uni_players p
    on p.id = case when p_direction = 'out' then t.player_out_id
                   else t.player_in_id end
  join public.uni_clubs c on c.id = p.club_id
  where t.gameweek_id = p_gw
  group by p.id, p.name, p.position, p.club_id, c.short_name, p.price
  order by count(*) desc, p.name
  limit greatest(coalesce(p_limit, 5), 0)
  offset greatest(coalesce(p_offset, 0), 0);
$$;
grant execute on function public.uni_gw_transfer_trends(uuid, text, int, int)
  to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 2. Cached leaderboards (rebuilt with the offset added).
-- ---------------------------------------------------------------------------

-- ---- uni_squad_values ------------------------------------------------------
drop function if exists public.uni_squad_values(int);
drop function if exists public.uni_squad_values_uncached(int);

create or replace function public.uni_squad_values_uncached(
  p_limit int default 5, p_offset int default 0)
returns table(rank int, squad_id uuid, team_name text, value numeric)
language sql
stable
security definer
set search_path = public, auth
as $$
  with per_squad as (
    select s.id, s.name, coalesce(sum(p.price), 0) as value
    from public.uni_squads s
    left join public.uni_squad_players sp on sp.squad_id = s.id
    left join public.uni_players p on p.id = sp.player_id
    group by s.id, s.name
  )
  select row_number() over (order by value desc, name)::int, id, name, value
  from per_squad
  order by value desc, name
  limit greatest(coalesce(p_limit, 5), 0)
  offset greatest(coalesce(p_offset, 0), 0);
$$;
revoke all on function public.uni_squad_values_uncached(int, int)
  from anon, authenticated, service_role;

create or replace function public.uni_squad_values(
  p_limit int default 5, p_offset int default 0)
returns table(rank int, squad_id uuid, team_name text, value numeric)
language plpgsql
security definer
set search_path = public, app
as $$
declare
  v jsonb;
  k text := 'std:values:' || p_limit::text || ':' || p_offset::text;
begin
  v := app.uni_cache_get(k);
  if v is null then
    select coalesce(jsonb_agg(to_jsonb(t)), '[]'::jsonb) into v
      from public.uni_squad_values_uncached(p_limit, p_offset) t;
    perform app.uni_cache_put(k, v, 60);
  end if;
  return query
    select (x.rank)::int, (x.squad_id)::uuid, (x.team_name)::text,
           (x.value)::numeric
      from jsonb_to_recordset(v)
        as x(rank int, squad_id uuid, team_name text, value numeric);
end;
$$;
grant execute on function public.uni_squad_values(int, int)
  to anon, authenticated, service_role;

-- ---- uni_best_leagues ------------------------------------------------------
drop function if exists public.uni_best_leagues(int);
drop function if exists public.uni_best_leagues_uncached(int);

create or replace function public.uni_best_leagues_uncached(
  p_limit int default 5, p_offset int default 0)
returns table(rank int, league_id uuid, league_name text, avg_points numeric,
              members bigint)
language sql
stable
security definer
set search_path = public, auth
as $$
  with finished as (
    select id from public.uni_gameweeks where is_finished
  ),
  member_pts as (
    select l.id as league_id, s.id as squad_id,
           coalesce(sum(r.total_points) filter (where f.id is not null), 0)
             as pts
    from public.uni_leagues l
    join public.uni_squads s on (
      not l.is_private
      or exists (select 1 from public.uni_league_members m
                 where m.league_id = l.id and m.squad_id = s.id)
    )
    left join public.uni_squad_results r on r.squad_id = s.id
    left join finished f on f.id = r.gameweek_id
    group by l.id, s.id
  ),
  agg as (
    select l.id, l.name,
           count(mp.squad_id)::bigint as members,
           case when count(mp.squad_id) > 0
                then round(avg(mp.pts)::numeric, 1) else 0 end as avg_points
    from public.uni_leagues l
    left join member_pts mp on mp.league_id = l.id
    group by l.id, l.name
  )
  select row_number() over (order by avg_points desc, name)::int,
         id, name, avg_points, members
  from agg
  order by avg_points desc, name
  limit greatest(coalesce(p_limit, 5), 0)
  offset greatest(coalesce(p_offset, 0), 0);
$$;
revoke all on function public.uni_best_leagues_uncached(int, int)
  from anon, authenticated, service_role;

create or replace function public.uni_best_leagues(
  p_limit int default 5, p_offset int default 0)
returns table(rank int, league_id uuid, league_name text, avg_points numeric,
              members bigint)
language plpgsql
security definer
set search_path = public, app
as $$
declare
  v jsonb;
  k text := 'lg:best:' || p_limit::text || ':' || p_offset::text;
begin
  v := app.uni_cache_get(k);
  if v is null then
    select coalesce(jsonb_agg(to_jsonb(t)), '[]'::jsonb) into v
      from public.uni_best_leagues_uncached(p_limit, p_offset) t;
    perform app.uni_cache_put(k, v, 60);
  end if;
  return query
    select (x.rank)::int, (x.league_id)::uuid, (x.league_name)::text,
           (x.avg_points)::numeric, (x.members)::bigint
      from jsonb_to_recordset(v)
        as x(rank int, league_id uuid, league_name text, avg_points numeric,
             members bigint);
end;
$$;
grant execute on function public.uni_best_leagues(int, int)
  to anon, authenticated, service_role;
