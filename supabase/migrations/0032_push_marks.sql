-- Push de-duplication marks.
--
-- The hourly deadline scanner (push-send `deadline-scan`) must send each
-- reminder window exactly once per gameweek. A row here records that a window
-- has already fired. Only the service role (edge functions) reads or writes
-- this table, so RLS is enabled with no policies.

create table if not exists app.push_marks (
  gameweek_id uuid not null references app.gameweeks(id) on delete cascade,
  reminder    text not null check (reminder in ('24h', '1h')),
  sent_at     timestamptz not null default now(),
  primary key (gameweek_id, reminder)
);

alter table app.push_marks enable row level security;

-- No grants: the anon/authenticated roles never touch this table.
revoke all on app.push_marks from anon, authenticated;
