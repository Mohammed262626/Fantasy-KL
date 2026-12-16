-- =========================================================
-- 0068 — More > Status: which gameweek the tab opens on
-- =========================================================
-- The Status tab used to open on the last *scored* gameweek, so it lagged
-- behind the one being played (and, before any scoring, could sit on GW1).
-- The server now owns the choice: the newest gameweek whose deadline has
-- passed (being played or finished), else the open transfer window, else the
-- newest row. The app only reads this id and fetches each card by it, so the
-- whole tab stays server-computed.

create or replace function public.uni_status_gameweek()
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select id from public.uni_gameweeks
      where deadline <= now()
      order by number desc
      limit 1),
    (select id from public.uni_gameweeks
      where is_current
      order by number
      limit 1),
    (select id from public.uni_gameweeks
      order by number desc
      limit 1)
  );
$$;

revoke all on function public.uni_status_gameweek() from public;
grant execute on function public.uni_status_gameweek() to authenticated;
