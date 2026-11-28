-- 0007 — global gameweek ranking
--
-- `app.get_gameweek_ranking` was `security invoker`, so the owner-only RLS on
-- app.entries filtered its join down to the caller's own row: every manager
-- saw a one-person "ranking". Make it `security definer` like the leaderboard
-- views (0003), exposing only public ranking columns.
--
-- Safe to re-run.

create or replace function app.get_gameweek_ranking(p_gameweek_id uuid)
returns table (
  entry_id uuid,
  username text,
  team_name text,
  gw_points int,
  gw_rank bigint
)
language sql
stable
security definer
set search_path = app
as $$
  select
    r.entry_id,
    pr.username,
    e.name,
    r.total_points,
    rank() over (order by r.total_points desc)
  from app.entry_gameweek_results r
  join app.entries e on e.id = r.entry_id
  join app.profiles pr on pr.id = e.user_id
  where r.gameweek_id = p_gameweek_id;
$$;

grant execute on function app.get_gameweek_ranking(uuid) to authenticated;