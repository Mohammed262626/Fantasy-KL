-- =========================================================
-- 0002b — public bridge views (the REST surface)
-- =========================================================
-- The Flutter app talks to PostgREST through the default `public`
-- schema, while every game table lives in `app`. These thin,
-- auto-updatable views mirror each table 1:1.
--
-- All views are security_invoker, so RLS + grants on the underlying
-- app tables still apply to the caller (0003 restores those grants).
-- public.leaderboard is deliberately flipped to security_invoker=false
-- by 0003 right after this file, so it ranks every entry instead of
-- being filtered down to the caller's own row by owner-only RLS.
--
-- Writes never flow through these views: all mutations go through
-- security definer RPCs (create_my_entry, squad_*, validate_and_save_
-- lineup, apply_transfers, admin RPCs). Views only need SELECT.

create or replace view public.profiles
  with (security_invoker = true) as select * from app.profiles;

create or replace view public.real_teams
  with (security_invoker = true) as select * from app.real_teams;

create or replace view public.players
  with (security_invoker = true) as select * from app.players;

create or replace view public.gameweeks
  with (security_invoker = true) as select * from app.gameweeks;

create or replace view public.fixtures
  with (security_invoker = true) as select * from app.fixtures;

create or replace view public.entries
  with (security_invoker = true) as select * from app.entries;

create or replace view public.squad_players
  with (security_invoker = true) as select * from app.squad_players;

create or replace view public.lineups
  with (security_invoker = true) as select * from app.lineups;

create or replace view public.lineup_players
  with (security_invoker = true) as select * from app.lineup_players;

create or replace view public.transfers
  with (security_invoker = true) as select * from app.transfers;

create or replace view public.player_gameweek_stats
  with (security_invoker = true) as select * from app.player_gameweek_stats;

create or replace view public.entry_gameweek_results
  with (security_invoker = true) as select * from app.entry_gameweek_results;

create or replace view public.scoring_rules
  with (security_invoker = true) as select * from app.scoring_rules;

-- global ranking, exposed to the API (security fixed by 0003)
create or replace view public.leaderboard
  with (security_invoker = true) as select * from app.v_leaderboard;
