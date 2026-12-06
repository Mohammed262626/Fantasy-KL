-- =========================================================
-- 0028 — University app: automatic General + Batch leagues
-- =========================================================
-- No create/join: every squad belongs to the General league, and every
-- manager also belongs to the league of their app.profiles.batch.
-- Standings read the stored GW results (hits + auto-subs included).

create or replace function public.uni_general_standings()
returns table (
  rank int,
  rank_change int,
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
  with latest as (
    select id from public.uni_gameweeks
    where is_finished
    order by number desc
    limit 1
  ),
  per_squad as (
    select
      s.id as squad_id,
      s.name as team_name,
      coalesce(sum(r.total_points) filter (
        where r.gameweek_id in (select id from public.uni_gameweeks where is_finished)
      ), 0)::int as total_points,
      coalesce((
        select r2.total_points
        from public.uni_squad_results r2
        where r2.squad_id = s.id
          and r2.gameweek_id = (select id from latest)
      ), 0)::int as gw_points
    from public.uni_squads s
    left join public.uni_squad_results r on r.squad_id = s.id
    group by s.id, s.name
  ),
  ranked as (
    select
      *,
      row_number() over (order by total_points desc, gw_points desc, team_name) as rnk,
      row_number() over (order by (total_points - gw_points) desc, team_name) as prev_rnk
    from per_squad
  )
  select
    rnk::int,
    (prev_rnk - rnk)::int,
    squad_id,
    team_name,
    gw_points,
    total_points
  from ranked
  order by rnk;
$$;

create or replace function public.uni_batch_standings(p_batch text)
returns table (
  rank int,
  rank_change int,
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
  with latest as (
    select id from public.uni_gameweeks
    where is_finished
    order by number desc
    limit 1
  ),
  per_squad as (
    select
      s.id as squad_id,
      s.name as team_name,
      coalesce(sum(r.total_points) filter (
        where r.gameweek_id in (select id from public.uni_gameweeks where is_finished)
      ), 0)::int as total_points,
      coalesce((
        select r2.total_points
        from public.uni_squad_results r2
        where r2.squad_id = s.id
          and r2.gameweek_id = (select id from latest)
      ), 0)::int as gw_points
    from public.uni_squads s
    join app.profiles p on p.id = s.user_id
    left join public.uni_squad_results r on r.squad_id = s.id
    where p.batch is not null
      and btrim(p.batch) = btrim(p_batch)
    group by s.id, s.name
  ),
  ranked as (
    select
      *,
      row_number() over (order by total_points desc, gw_points desc, team_name) as rnk,
      row_number() over (order by (total_points - gw_points) desc, team_name) as prev_rnk
    from per_squad
  )
  select
    rnk::int,
    (prev_rnk - rnk)::int,
    squad_id,
    team_name,
    gw_points,
    total_points
  from ranked
  order by rnk;
$$;

revoke all on function public.uni_general_standings() from public;
revoke all on function public.uni_batch_standings(text) from public;

grant execute on function public.uni_general_standings() to authenticated;
grant execute on function public.uni_batch_standings(text) to authenticated;