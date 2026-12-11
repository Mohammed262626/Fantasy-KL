-- pgTAP: Batch 31 / Batch 12 rosters (migrations 0035–0036) and the GW2
-- group schedule (migration 0037).

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select plan(27);

-- ---------- clubs ----------
select is(
  (select count(distinct short_name) from public.uni_clubs
   where short_name in ('B31', 'B12')),
  2::bigint, 'Batch 31 and Batch 12 clubs exist');

select is(
  (select count(*) from public.uni_players p
   join public.uni_clubs c on c.id = p.club_id
   where c.short_name = 'B31' and p.is_active),
  20::bigint, 'Batch 31 has 20 active players');

select is(
  (select count(*) from public.uni_players p
   join public.uni_clubs c on c.id = p.club_id
   where c.short_name = 'B12' and p.is_active),
  15::bigint, 'Batch 12 has 15 active players');

-- ---------- Batch 31 position split (2 GK / 7 DEF / 10 MID / 1 FWD) ----------
select is(
  (select count(*) from public.uni_players p
   join public.uni_clubs c on c.id = p.club_id
   where c.short_name = 'B31' and p.position = 'GK'),
  2::bigint, 'Batch 31 has 2 goalkeepers');

select is(
  (select count(*) from public.uni_players p
   join public.uni_clubs c on c.id = p.club_id
   where c.short_name = 'B31' and p.position = 'DEF'),
  7::bigint, 'Batch 31 has 7 defenders');

select is(
  (select count(*) from public.uni_players p
   join public.uni_clubs c on c.id = p.club_id
   where c.short_name = 'B31' and p.position = 'MID'),
  10::bigint, 'Batch 31 has 10 midfielders (wingers included)');

select is(
  (select count(*) from public.uni_players p
   join public.uni_clubs c on c.id = p.club_id
   where c.short_name = 'B31' and p.position = 'FWD'),
  1::bigint, 'Batch 31 has 1 forward');

-- ---------- Batch 12 position split (1 GK / 4 DEF / 5 MID / 5 FWD) ----------
select is(
  (select count(*) from public.uni_players p
   join public.uni_clubs c on c.id = p.club_id
   where c.short_name = 'B12' and p.position = 'GK'),
  1::bigint, 'Batch 12 has 1 goalkeeper');

select is(
  (select count(*) from public.uni_players p
   join public.uni_clubs c on c.id = p.club_id
   where c.short_name = 'B12' and p.position = 'DEF'),
  4::bigint, 'Batch 12 has 4 defenders');

select is(
  (select count(*) from public.uni_players p
   join public.uni_clubs c on c.id = p.club_id
   where c.short_name = 'B12' and p.position = 'MID'),
  5::bigint, 'Batch 12 has 5 midfielders');

select is(
  (select count(*) from public.uni_players p
   join public.uni_clubs c on c.id = p.club_id
   where c.short_name = 'B12' and p.position = 'FWD'),
  5::bigint, 'Batch 12 has 5 forwards');

select is(
  (select count(*) from (
     select p.club_id, p.name, p.position
     from public.uni_players p
     join public.uni_clubs c on c.id = p.club_id
     where c.short_name in ('B31', 'B12')
     group by p.club_id, p.name, p.position
     having count(*) > 1
   ) d),
  0::bigint, 'no duplicate name within the new batches and positions');

-- ---------- managers can read the new data ----------
select set_config('request.jwt.claims',
  '{"role":"authenticated","sub":"e0000000-0000-0000-0000-000000000001"}', true);
set local role authenticated;

select is(
  (select count(distinct c.short_name) from public.uni_clubs c
   where c.short_name in ('B31', 'B12')),
  2::bigint, 'a signed-in manager can read the new clubs');

select is(
  (select count(*) from public.uni_players p
   join public.uni_clubs c on c.id = p.club_id
   where c.short_name = 'B31'),
  20::bigint, 'a signed-in manager can read the Batch 31 squad');

-- ---------- gameweek schedule: three rounds of two matches (migration 0039) ----------
select is(
  (select count(*) from public.uni_gameweeks),
  3::bigint, 'three gameweeks exist');

select is(
  (select count(*) from public.uni_gameweeks where is_current),
  1::bigint, 'exactly one gameweek is current');

select is(
  (select is_current and not is_finished from public.uni_gameweeks where number = 1),
  true, 'gameweek 1 is the open, unfinished round');

select is(
  (select count(*) from public.uni_fixtures f
   join public.uni_gameweeks g on g.id = f.gameweek_id
   where g.number = 1),
  2::bigint, 'gameweek 1 has two fixtures');

select is(
  (select string_agg(h.short_name || 'x' || a.short_name, ',' order by f.kickoff_at)
   from public.uni_fixtures f
   join public.uni_gameweeks g on g.id = f.gameweek_id
   join public.uni_clubs h on h.id = f.home_club_id
   join public.uni_clubs a on a.id = f.away_club_id
   where g.number = 1),
  'B33xB34,B31xB30', 'gameweek 1 pairings match the published schedule');

select is(
  (select count(*) from public.uni_fixtures f
   join public.uni_gameweeks g on g.id = f.gameweek_id
   where g.number = 2),
  2::bigint, 'gameweek 2 has two fixtures');

select is(
  (select string_agg(h.short_name || 'x' || a.short_name, ',' order by f.kickoff_at)
   from public.uni_fixtures f
   join public.uni_gameweeks g on g.id = f.gameweek_id
   join public.uni_clubs h on h.id = f.home_club_id
   join public.uni_clubs a on a.id = f.away_club_id
   where g.number = 2),
  'B33xB12,B31xB35', 'gameweek 2 pairings match the published schedule');

select is(
  (select count(*) from public.uni_fixtures f
   join public.uni_gameweeks g on g.id = f.gameweek_id
   where g.number = 3),
  2::bigint, 'gameweek 3 has two fixtures');

select is(
  (select string_agg(h.short_name || 'x' || a.short_name, ',' order by f.kickoff_at)
   from public.uni_fixtures f
   join public.uni_gameweeks g on g.id = f.gameweek_id
   join public.uni_clubs h on h.id = f.home_club_id
   join public.uni_clubs a on a.id = f.away_club_id
   where g.number = 3),
  'B34xB12,B35xB30', 'gameweek 3 pairings match the published schedule');

select is(
  (select bool_and(
            g.deadline = (select min(f.kickoff_at) from public.uni_fixtures f
                          where f.gameweek_id = g.id) - interval '1 hour')
   from public.uni_gameweeks g),
  true, 'every deadline is one hour before that round''s first kickoff');

select is(
  (select g.deadline from public.uni_gameweeks g where g.number = 1),
  timestamptz '2026-12-12 12:30:00+00',
  'gameweek 1 deadline is 2:30 PM Khartoum on Dec 12');

select is(
  (select g.deadline from public.uni_gameweeks g where g.number = 2),
  timestamptz '2026-12-14 12:30:00+00',
  'gameweek 2 deadline is 2:30 PM Khartoum on Dec 14');

select is(
  (select g.deadline from public.uni_gameweeks g where g.number = 3),
  timestamptz '2026-12-16 12:30:00+00',
  'gameweek 3 deadline is 2:30 PM Khartoum on Dec 16');

select * from finish();
rollback;
