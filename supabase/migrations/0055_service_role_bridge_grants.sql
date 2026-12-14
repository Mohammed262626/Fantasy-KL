-- =========================================================
-- 0055 — service_role may read the app schema behind the bridge views
-- =========================================================
-- `public.*` holds thin bridge views over the private `app` schema, created
-- with `security_invoker = true`. With that option the caller's own privileges
-- apply to the underlying tables, and `service_role` was never granted
-- anything in `app` — so every server-side read through a bridge view failed
-- with 42501:
--
--   * publish-gameweek's admin check  → `db.from("profiles")` → 403 admin_only
--   * push-send's admin check         → the app's push buttons never fired
--   * everything else the functions read through a bridge view (players,
--     fixtures, entries, player_gameweek_stats, …)
--
-- Both functions run with the service-role key, which never leaves the server,
-- so a read grant in the private schema is safe: no client can reach it. Doing
-- it once, for the whole schema plus future tables, means the next bridge view
-- cannot reintroduce the same silent failure.

grant usage on schema app to service_role;
grant select on all tables in schema app to service_role;

alter default privileges in schema app grant select on tables to service_role;
