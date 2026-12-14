-- pgTAP: the Postgres-native read cache (0062) and list pagination (0063).
-- The cache is the "Redis-style" read layer for this stack: a short-lived
-- table that the recompute-heavy read models fill, and that any write to the
-- rows behind them clears.

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

-- ---- fixtures: six brand-new players, so the newest page is deterministic --
insert into public.uni_clubs (id, name, short_name)
values ('c0000000-0000-0000-0000-000000000001', 'Cache FC', 'CAC');

insert into public.uni_players
  (id, club_id, name, position, price, is_active, created_at)
values
  ('d0000000-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001', 'Cache P1', 'GK', 4.0, true, now() + interval '1 minute'),
  ('d0000000-0000-0000-0000-000000000002', 'c0000000-0000-0000-0000-000000000001', 'Cache P2', 'GK', 4.0, true, now() + interval '2 minutes'),
  ('d0000000-0000-0000-0000-000000000003', 'c0000000-0000-0000-0000-000000000001', 'Cache P3', 'GK', 4.0, true, now() + interval '3 minutes'),
  ('d0000000-0000-0000-0000-000000000004', 'c0000000-0000-0000-0000-000000000001', 'Cache P4', 'GK', 4.0, true, now() + interval '4 minutes'),
  ('d0000000-0000-0000-0000-000000000005', 'c0000000-0000-0000-0000-000000000001', 'Cache P5', 'GK', 4.0, true, now() + interval '5 minutes'),
  ('d0000000-0000-0000-0000-000000000006', 'c0000000-0000-0000-0000-000000000001', 'Cache P6', 'GK', 4.0, true, now() + interval '6 minutes');

-- ---- the cache primitives --------------------------------------------------
select app.uni_cache_put('unit:key', '{"v":1}'::jsonb, 60);
select is(app.uni_cache_get('unit:key'), '{"v":1}'::jsonb,
          'cache: a value round-trips');

select app.uni_cache_put('unit:ttl', '{"v":2}'::jsonb, 60);
update app.uni_cache set expires_at = now() - interval '1 second'
 where key = 'unit:ttl';
select is(app.uni_cache_get('unit:ttl'), null,
          'cache: an expired entry is a miss');

select app.uni_cache_clear();
select is((select count(*)::int from app.uni_cache), 0,
          'cache: clear empties the store');

-- ---- a write to a cached table busts the cache -----------------------------
select app.uni_cache_put('unit:bust', '{"v":3}'::jsonb, 60);
update public.uni_players set price = price
 where id = 'd0000000-0000-0000-0000-000000000001';
select is((select count(*)::int from app.uni_cache), 0,
          'cache: a write to a cached table drops every entry');

-- ---- a read model caches itself --------------------------------------------
select count(*) from public.uni_general_standings();
select ok(
  (select count(*)::int from app.uni_cache where key = 'std:general') = 1,
  'cache: the standings read model populates its key');
select is(
  (select value from app.uni_cache where key = 'std:general'),
  (select coalesce(jsonb_agg(to_jsonb(t)), '[]'::jsonb)
     from public.uni_general_standings_uncached() t),
  'cache: the cached payload matches a fresh recompute');
select is(
  (select count(*)::int from public.uni_general_standings()),
  (select count(*)::int from public.uni_general_standings_uncached()),
  'cache: the wrapper returns the same number of rows');

-- ---- pagination: exact windows ---------------------------------------------
select is(
  (select array_agg(player_id) from public.uni_new_players(3, 0)),
  array['d0000000-0000-0000-0000-000000000006',
        'd0000000-0000-0000-0000-000000000005',
        'd0000000-0000-0000-0000-000000000004']::uuid[],
  'paging: the first page is the newest rows, in order');
select is(
  (select array_agg(player_id) from public.uni_new_players(3, 3)),
  array['d0000000-0000-0000-0000-000000000003',
        'd0000000-0000-0000-0000-000000000002',
        'd0000000-0000-0000-0000-000000000001']::uuid[],
  'paging: the second page continues from the offset');
select is(
  (select array_agg(player_id) from public.uni_new_players(3)),
  (select array_agg(player_id) from public.uni_new_players(3, 0)),
  'paging: the offset defaults to the top of the list');

-- ---- pagination: cached leaderboards ---------------------------------------
select is(
  (select count(*)::int from (
     select squad_id from public.uni_squad_values(2, 0)
     intersect
     select squad_id from public.uni_squad_values(2, 2)) x),
  0, 'paging: cached squad-value pages do not overlap');

select * from finish();
rollback;
