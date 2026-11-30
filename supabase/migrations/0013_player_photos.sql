-- 0013 — player photos
--
-- `photo_url` has existed since 0001; this migration only makes it explicit,
-- documents the contract and keeps other environments in sync (idempotent).
--
-- Contract: a public image URL. Empty/null is valid — the app then renders the
-- batch-kit avatar (batch colour + initials + jersey number), so every player
-- always has a picture.

alter table app.players add column if not exists photo_url text;

comment on column app.players.photo_url is
  'Player headshot URL. Null/empty = the client shows the batch-kit avatar.';

-- photos are fetched once and cached on the device, so they need no index
-- beyond the primary key.

notify pgrst, 'reload schema';
