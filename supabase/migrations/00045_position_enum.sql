-- =========================================================
-- 00045 — position vocabulary (runs before 0005_fpl_15_squads)
-- =========================================================
-- Postgres cannot USE an enum value in the same transaction that
-- ADDED it (error 55P04). The Supabase CLI wraps each migration file
-- in one transaction, so the ALTER TYPE must live in its own file
-- that commits before 0005 reclassifies the outfielders.

alter type app.position add value if not exists 'DEF';
alter type app.position add value if not exists 'MID';
alter type app.position add value if not exists 'FWD';
