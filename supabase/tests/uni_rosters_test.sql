-- pgTAP: the official Excel rosters (migration 0030) stay importable.
-- Counts use >= so admins can still add players from the admin panel.

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select plan(6);

select is(
  (select count(distinct short_name) from public.uni_clubs
   where short_name in ('B30', 'B33', 'B34', 'B35')),
  4::bigint, 'all four batches exist');

select ok(
  (select count(*) from public.uni_players where is_active) >= 81,
  'at least the 81 official players are active');

select ok(
  (select count(*) from public.uni_players
   where position = 'GK' and is_active) >= 7,
  'at least seven goalkeepers are available');

select ok(
  (select count(*) from public.uni_players
   where position = 'DEF' and is_active) >= 25,
  'at least twenty-five defenders are available');

select ok(
  (select count(*) from public.uni_players
   where position in ('MID', 'FWD') and is_active) >= 49,
  'at least forty-nine midfielders/forwards are available');

select is(
  (select count(*) from (
     select club_id, name, position
     from public.uni_players
     group by club_id, name, position
     having count(*) > 1
   ) d),
  0::bigint, 'no duplicate name within a batch and position');

select * from finish();
rollback;