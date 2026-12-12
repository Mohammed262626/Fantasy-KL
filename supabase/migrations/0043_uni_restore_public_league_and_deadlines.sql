-- =========================================================
-- 0043 — University app: restore the public league + deadline invariant
-- =========================================================
-- Two data drifts left the pgTAP suite red after the user clean-slate:
--
--   1. The default public league ('University League' / code UNI-2026) seeded
--      by 0020_uni_core.sql was deleted along with the other leagues, so the
--      Leagues screen has nothing on day one and uni_core_test #24 fails.
--   2. Gameweek 1's deadline had drifted to 13:00 UTC, breaking the invariant
--      "every deadline is one hour before that round's first kickoff" (its
--      first kickoff is 13:30 UTC), so batch31_12_test #24-25 fail.
--
-- Both statements are idempotent: the league insert skips an existing code and
-- the deadline update only touches rounds that are off the invariant.

insert into public.uni_leagues (name, code, is_private, owner_id)
values ('University League', 'UNI-2026', false, null)
on conflict (code) do nothing;

update public.uni_gameweeks g
set deadline = sub.first_kick - interval '1 hour'
from (
  select gameweek_id, min(kickoff_at) as first_kick
  from public.uni_fixtures
  group by gameweek_id
) sub
where g.id = sub.gameweek_id
  and g.deadline is distinct from sub.first_kick - interval '1 hour';
