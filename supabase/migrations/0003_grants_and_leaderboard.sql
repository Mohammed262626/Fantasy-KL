-- 0003 — restore API access + cross-entry leaderboard
-- Apply after the core/admin/RPC migrations. Safe to re-run.
--
-- Why: the app schema's USAGE/SELECT grants for `authenticated` were lost,
-- so every bridge view (security_invoker) returned 403. And the leaderboard
-- views were security_invoker, so owner-only RLS on app.entries reduced the
-- global table to the current user's own row.

-- 1) schema + table + function access for signed-in users
grant usage on schema app to authenticated;
grant select on all tables in schema app to authenticated;
grant execute on all functions in schema app to authenticated;

alter default privileges in schema app grant select on tables to authenticated;
alter default privileges in schema app grant execute on functions to authenticated;

-- 2) leaderboard reads every entry (it only exposes public ranking columns)
alter view app.v_leaderboard set (security_invoker = false);
alter view public.leaderboard set (security_invoker = false);
