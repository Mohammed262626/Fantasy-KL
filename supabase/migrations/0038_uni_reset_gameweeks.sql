-- =========================================================
-- 0038 — Reset gameweeks to a single fresh round
-- =========================================================
-- The league restarts the season with the 6-club group format. This wipes
-- every gameweek (cascading its fixtures, stats, transfers and stored results)
-- and recreates a single open gameweek with the published 6-match schedule.
--
--   Group 1: B30, B31, B35
--   Group 2: B33, B34, B12
--
-- All kickoffs are 3:30 PM Khartoum (13:30 UTC), Dec 12–17. The transfer
-- deadline is one hour before the first kickoff: 2:30 PM Khartoum (12:30 UTC)
-- on Dec 12. Future rounds are created from the admin panel (GWs tab).
--
-- Squads are not tied to a gameweek, so managers keep their squads; only the
-- round history is cleared.

delete from public.uni_gameweeks;

insert into public.uni_gameweeks
  (number, deadline, is_finished, is_current, transfers_locked)
values
  (1, timestamptz '2026-12-12 12:30:00+00', false, true, false);

with sched(day, home, away) as (
  values
    (date '2026-12-12', 'B33', 'B34'),  -- Saturday
    (date '2026-12-13', 'B31', 'B30'),  -- Sunday
    (date '2026-12-14', 'B33', 'B12'),  -- Monday
    (date '2026-12-15', 'B31', 'B35'),  -- Tuesday
    (date '2026-12-16', 'B34', 'B12'),  -- Wednesday
    (date '2026-12-17', 'B35', 'B30')   -- Thursday
)
insert into public.uni_fixtures
  (gameweek_id, home_club_id, away_club_id, kickoff_at, venue, status)
select
  g.id,
  h.id,
  a.id,
  (s.day + time '13:30')::timestamptz,
  'ملعب جامعة كسلا',
  'scheduled'
from sched s
join public.uni_gameweeks g on g.number = 1
join public.uni_clubs h on h.short_name = s.home
join public.uni_clubs a on a.short_name = s.away;
