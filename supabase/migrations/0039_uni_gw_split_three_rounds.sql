-- =========================================================
-- 0039 — Split the schedule into three normal gameweeks
-- =========================================================
-- Replaces the single double gameweek (migration 0038) with three ordinary
-- rounds of two matches each. Same fixtures, same 3:30 PM Khartoum kickoffs
-- (13:30 UTC), same groups:
--   Group 1: B30, B31, B35      Group 2: B33, B34, B12
--
--   GW1 | Dec 12: B33×B34   Dec 13: B31×B30   deadline Dec 12, 2:30 PM
--   GW2 | Dec 14: B33×B12   Dec 15: B31×B35   deadline Dec 14, 2:30 PM
--   GW3 | Dec 16: B34×B12   Dec 17: B35×B30   deadline Dec 16, 2:30 PM
--
-- Each deadline is one hour before that round's first kickoff. GW1 is the open
-- round; GW2 and GW3 open as the admin closes the previous one.

delete from public.uni_gameweeks;

insert into public.uni_gameweeks
  (number, deadline, is_finished, is_current, transfers_locked)
values
  (1, timestamptz '2026-12-12 12:30:00+00', false, true,  false),
  (2, timestamptz '2026-12-14 12:30:00+00', false, false, false),
  (3, timestamptz '2026-12-16 12:30:00+00', false, false, false);

with sched(gw, day, home, away) as (
  values
    (1, date '2026-12-12', 'B33', 'B34'),  -- Saturday
    (1, date '2026-12-13', 'B31', 'B30'),  -- Sunday
    (2, date '2026-12-14', 'B33', 'B12'),  -- Monday
    (2, date '2026-12-15', 'B31', 'B35'),  -- Tuesday
    (3, date '2026-12-16', 'B34', 'B12'),  -- Wednesday
    (3, date '2026-12-17', 'B35', 'B30')   -- Thursday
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
join public.uni_gameweeks g on g.number = s.gw
join public.uni_clubs h on h.short_name = s.home
join public.uni_clubs a on a.short_name = s.away;
