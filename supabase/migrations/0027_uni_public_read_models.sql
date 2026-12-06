-- =========================================================
-- 0027 — University app: public read models for Points/Transfers
-- =========================================================
-- uni_squad_results is readable only by its owner, so the Points tab
-- needs a security-definer helper for the league average/highest.
-- Ownership % likewise needs to count all squads (RLS hides them).

create or replace function public.uni_gw_summary(p_gw uuid)
returns table (managers bigint, avg_points numeric, top_points int)
language sql
security definer
stable
set search_path = public, auth
as $$
  select
    count(*)::bigint,
    round(avg(total_points)::numeric, 1),
    max(total_points)::int
  from public.uni_squad_results
  where gameweek_id = p_gw;
$$;

create or replace function public.uni_player_ownership()
returns table (player_id uuid, selected_pct numeric)
language sql
security definer
stable
set search_path = public, auth
as $$
  with total as (
    select greatest(count(*), 1)::numeric as n from public.uni_squads
  )
  select
    sp.player_id,
    round(100.0 * count(distinct sp.squad_id) / (select n from total), 1)
  from public.uni_squad_players sp
  group by sp.player_id;
$$;

revoke all on function public.uni_gw_summary(uuid) from public;
revoke all on function public.uni_player_ownership() from public;

grant execute on function public.uni_gw_summary(uuid) to authenticated;
grant execute on function public.uni_player_ownership() to authenticated;