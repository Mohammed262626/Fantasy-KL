-- 0008 — Free Hit chip
--
-- Postgres forbids using a new enum value in the same transaction that adds
-- it, so the value gets its own migration (same pattern as 00045).

alter type app.chip_type add value if not exists 'free_hit';