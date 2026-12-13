-- University-league push de-duplication marks.
--
-- push-send's `deadline-scan` fires the 24h / 1h deadline reminders exactly once
-- per gameweek. The legacy marks (`app.push_marks`) key on `app.gameweeks`, so
-- they cannot record university gameweeks — that is why the university league
-- never received a deadline reminder. This mirrors the legacy table for
-- `public.uni_gameweeks`, plus a public bridge view for the edge function (which
-- reaches the database only through the `public` schema via PostgREST).

create table if not exists app.uni_push_marks (
  gameweek_id uuid not null references public.uni_gameweeks(id) on delete cascade,
  reminder    text not null check (reminder in ('24h', '1h')),
  sent_at     timestamptz not null default now(),
  primary key (gameweek_id, reminder)
);

alter table app.uni_push_marks enable row level security;

-- Only the service role (edge functions) touches this table.
revoke all on app.uni_push_marks from anon, authenticated;
grant all on app.uni_push_marks to service_role;

create or replace view public.uni_push_marks
  with (security_invoker = true) as select * from app.uni_push_marks;

grant select, insert, update, delete on public.uni_push_marks to service_role;
