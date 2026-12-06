-- pgTAP: University app core schema (0020_uni_core.sql).
--
-- Schema shape, constraints/indexes, RLS coverage and the live seed.

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

-- ---------------------------------------------------------------------------
-- tables
-- ---------------------------------------------------------------------------
select has_table('public', 'uni_clubs', 'uni_clubs exists');
select has_table('public', 'uni_players', 'uni_players exists');
select has_table('public', 'uni_squads', 'uni_squads exists');
select has_table('public', 'uni_squad_players', 'uni_squad_players exists');
select has_table('public', 'uni_gameweeks', 'uni_gameweeks exists');
select has_table('public', 'uni_fixtures', 'uni_fixtures exists');
select has_table('public', 'uni_player_stats', 'uni_player_stats exists');
select has_table('public', 'uni_transfers', 'uni_transfers exists');
select has_table('public', 'uni_leagues', 'uni_leagues exists');
select has_table('public', 'uni_league_members', 'uni_league_members exists');

-- ---------------------------------------------------------------------------
-- position vocabulary + squad constraints
-- ---------------------------------------------------------------------------
select ok(
  exists (
    select 1 from pg_constraint
    where conrelid = 'public.uni_players'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) like '%position%'
  ),
  'players.position has a CHECK constraint'
);

select has_index('public', 'uni_squad_players', 'uni_squad_one_captain',
  'one captain per squad');
select has_index('public', 'uni_squad_players', 'uni_squad_one_vice',
  'one vice-captain per squad');
select has_index('public', 'uni_squad_players', 'uni_squad_sub_order',
  'bench sub_order is unique per squad');

select ok(
  exists (
    select 1 from pg_constraint
    where conrelid = 'public.uni_squad_players'::regclass
      and contype = 'u'
  ),
  'a player cannot appear twice in one squad'
);

-- ---------------------------------------------------------------------------
-- RLS enabled on all ten tables
-- ---------------------------------------------------------------------------
select is(
  (select count(*) from pg_class c
   join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public'
     and c.relname in (
       'uni_clubs','uni_players','uni_squads','uni_squad_players',
       'uni_gameweeks','uni_fixtures','uni_player_stats','uni_transfers',
       'uni_leagues','uni_league_members'
     )
     and c.relrowsecurity),
  10::bigint,
  'RLS enabled on every uni_* table'
);

select is(
  (select count(*) from pg_policies
   where schemaname = 'public' and tablename = 'uni_squads'),
  1::bigint,
  'squads have exactly the owner policy'
);

select ok(
  exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'uni_squads'
      and qual like '%user_id%'
  ),
  'squad policy is owner-scoped'
);

-- ---------------------------------------------------------------------------
-- live seed
-- ---------------------------------------------------------------------------
select ok((select count(*) from public.uni_clubs) >= 4,
  'clubs seeded from the live app');
select ok((select count(*) from public.uni_players) >= 50,
  'players seeded from the live app');
select ok((select count(*) from public.uni_gameweeks) >= 2,
  'gameweeks seeded from the live app');
select ok((select count(*) from public.uni_fixtures) >= 1,
  'fixtures seeded from the live app');

select is(
  (select count(*) from public.uni_gameweeks where is_current),
  1::bigint,
  'exactly one current gameweek'
);

select ok(
  exists (select 1 from public.uni_leagues where code = 'UNI-2026'),
  'default public league seeded'
);

select is(
  (select count(*) from public.uni_players where position not in ('GK','DEF','MID','FWD')),
  0::bigint,
  'all seeded players have a valid position'
);

select * from finish();
rollback;