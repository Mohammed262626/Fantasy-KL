-- The push bridge views are security_invoker, so PostgREST checks the caller's
-- privileges on the underlying app tables. service_role was missing SELECT on
-- app.gameweeks / app.entry_gameweek_results and SELECT/INSERT on app.push_marks
-- (the public views only had grants on the views themselves), which made every
-- push query come back empty. Grant the service role exactly what push-send uses.

grant select on app.gameweeks to service_role;
grant select on app.entry_gameweek_results to service_role;
grant select, insert on app.push_marks to service_role;

-- push_marks is internal bookkeeping: no client role should reach it directly.
revoke all on public.push_marks from anon, authenticated;
