-- =========================================================
-- 0037 — Gameweek 2 group schedule (6 clubs, 6 fixtures)
-- =========================================================
-- The league split the batches into two groups:
--   Group 1: B30, B31, B35
--   Group 2: B33, B34, B12
-- Gameweek 2 is a double gameweek: every club plays twice.
--
-- Replaces the previous GW2 pairings (B30×B34, B35×B33) with the published
-- schedule. Only GW2 fixture rows are removed; GW1/GW3 fixtures, squads,
-- transfers and results are untouched.
--
-- All kickoffs are 3:30 PM Khartoum (13:30 UTC). The transfer deadline is one
-- hour before the first kickoff: 2:30 PM Khartoum (12:30 UTC) on Dec 12.

delete from public.uni_fixtures f
using public.uni_gameweeks g
where f.gameweek_id = g.id and g.number = 2;

update public.uni_gameweeks
set deadline = timestamptz '2026-12-12 12:30:00+00'
where number = 2;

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
join public.uni_gameweeks g on g.number = 2
join public.uni_clubs h on h.short_name = s.home
join public.uni_clubs a on a.short_name = s.away;
