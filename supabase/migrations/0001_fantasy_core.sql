-- =========================================================
-- KaMSA Fantasy League — Schema (futsal fantasy, v1)
-- Classic FPL mechanics adapted: budget 100.0M,
-- squad of 7 (1 GK + 6 outfield), start 5, bench 2,
-- 1 free transfer/GW (bank max 2), chips: BB/TC/WC.
-- =========================================================

create schema if not exists app;

create extension if not exists "pgcrypto";

-- ---------- ENUMS ----------
create type app.user_role as enum ('manager', 'admin');
create type app.position as enum ('GK', 'OUT');
create type app.player_status as enum ('available', 'injured', 'suspended', 'unavailable');
create type app.fixture_status as enum ('scheduled', 'live', 'played', 'postponed', 'cancelled');
create type app.chip_type as enum ('wildcard', 'bench_boost', 'triple_captain');

-- ---------- PROFILES ----------
create table app.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique not null,
  display_name text not null,
  batch text not null,                 -- e.g. "Batch 22"
  role app.user_role not null default 'manager',
  language text not null default 'ar', -- 'ar' | 'en'
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- auto-create profile on signup
create or replace function app.handle_new_user() returns trigger
language plpgsql security definer set search_path = app, public as $$
begin
  insert into app.profiles (id, username, display_name, batch)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'username', 'player_' || substr(gen_random_uuid()::text, 1, 8)),
    coalesce(new.raw_user_meta_data->>'display_name', new.raw_user_meta_data->>'name', 'Player'),
    coalesce(new.raw_user_meta_data->>'batch', 'Batch 00')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

-- (trigger attached after verification of auth users table)

-- ---------- REAL TEAMS & PLAYERS ----------
create table app.real_teams (
  id uuid primary key default gen_random_uuid(),
  name text unique not null,          -- Arabic name
  name_en text,
  short_code text unique,             -- e.g. "MED"
  logo_url text,
  created_at timestamptz not null default now()
);

create table app.players (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references app.real_teams(id) on delete cascade,
  name text not null,
  name_en text,
  position app.position not null,     -- GK or OUT
  price numeric(4,1) not null default 4.0 check (price >= 2.0 and price <= 15.0),
  status app.player_status not null default 'available',
  photo_url text,
  created_at timestamptz not null default now()
);
create index players_team_idx on app.players(team_id);
create index players_status_idx on app.players(status);
create index players_position_idx on app.players(position);

-- ---------- GAMEWEEKS & FIXTURES ----------
create table app.gameweeks (
  id uuid primary key default gen_random_uuid(),
  number int not null unique,
  title text not null,
  starts_at timestamptz not null,      -- first kickoff of the GW
  deadline_at timestamptz not null,    -- lineup lock
  lock_free_transfers int not null default 1,  -- free transfers granted (rollover handled app-side)
  is_published boolean not null default false,
  published_at timestamptz,
  created_at timestamptz not null default now()
);

create table app.fixtures (
  id uuid primary key default gen_random_uuid(),
  gameweek_id uuid not null references app.gameweeks(id) on delete cascade,
  home_team_id uuid not null references app.real_teams(id),
  away_team_id uuid not null references app.real_teams(id),
  kickoff_at timestamptz not null,
  original_kickoff_at timestamptz,      -- kept when postponed
  venue text,
  home_goals int,                       -- final score (for display)
  away_goals int,
  status app.fixture_status not null default 'scheduled',
  created_at timestamptz not null default now()
);
create index fixtures_gw_idx on app.fixtures(gameweek_id);
create index fixtures_status_idx on app.fixtures(status);

-- ---------- FANTASY ENTRIES ----------
create table app.entries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references app.profiles(id) on delete cascade,
  name text not null default 'فريقي',
  total_points int not null default 0,
  free_transfers_bank int not null default 1 check (free_transfers_bank between 1 and 2), -- rollover cap 2
  chip_wildcard_gw int,                 -- gameweek number chip was used (null = unused)
  chip_bench_boost_gw int,
  chip_triple_captain_gw int,
  joined_gw int,                        -- GW number the entry joined (score 0 before)
  created_at timestamptz not null default now()
);

create table app.squad_players (
  id uuid primary key default gen_random_uuid(),
  entry_id uuid not null references app.entries(id) on delete cascade,
  player_id uuid not null references app.players(id),
  purchased_price numeric(4,1) not null,
  purchased_gw int not null,
  created_at timestamptz not null default now(),
  unique(entry_id, player_id)
);
create index squad_players_entry_idx on app.squad_players(entry_id);

-- ---------- LINEUPS (per gameweek) ----------
create table app.lineups (
  id uuid primary key default gen_random_uuid(),
  entry_id uuid not null references app.entries(id) on delete cascade,
  gameweek_id uuid not null references app.gameweeks(id) on delete cascade,
  captain_player_id uuid not null references app.players(id),
  vice_player_id uuid references app.players(id),
  chip app.chip_type,                   -- chip active this GW (nullable)
  on_time boolean not null default true,
  computed_points int,                  -- filled by scoring engine
  points_applied boolean not null default false,
  created_at timestamptz not null default now(),
  unique(entry_id, gameweek_id)
);

create table app.lineup_players (
  lineup_id uuid not null references app.lineups(id) on delete cascade,
  player_id uuid not null references app.players(id),
  is_starter boolean not null default true,  -- 5 starters, 2 bench
  slot int not null,                          -- position on pitch/bench
  primary key (lineup_id, player_id)
);

-- ---------- TRANSFERS ----------
create table app.transfers (
  id uuid primary key default gen_random_uuid(),
  entry_id uuid not null references app.entries(id) on delete cascade,
  gameweek_id uuid references app.gameweeks(id),
  player_in uuid not null references app.players(id),
  player_out uuid references app.players(id),   -- null when adding to empty squad
  points_hit int not null default 0,            -- extra transfer penalty that GW
  created_at timestamptz not null default now()
);
create index transfers_entry_idx on app.transfers(entry_id);

-- ---------- STATS (admin-entered, per fixture) ----------
create table app.player_gameweek_stats (
  id uuid primary key default gen_random_uuid(),
  fixture_id uuid not null references app.fixtures(id) on delete cascade,
  player_id uuid not null references app.players(id) on delete cascade,
  played boolean not null default false,   -- actually participated
  was_starter boolean not null default false,
  goals int not null default 0 check (goals >= 0),
  own_goals int not null default 0 check (own_goals >= 0),
  assists int not null default 0 check (assists >= 0),
  saves int not null default 0 check (saves >= 0),
  conceded int not null default 0 check (conceded >= 0),
  yellow_cards int not null default 0 check (yellow_cards in (0,1)),
  red_cards int not null default 0 check (red_cards in (0,1)),
  motm boolean not null default false,
  points int not null default 0,           -- computed by engine at publish
  created_at timestamptz not null default now(),
  unique(fixture_id, player_id)
);
create index stats_fixture_idx on app.player_gameweek_stats(fixture_id);

-- ---------- ENTRY GW RESULTS (engine output) ----------
create table app.entry_gameweek_results (
  entry_id uuid not null references app.entries(id) on delete cascade,
  gameweek_id uuid not null references app.gameweeks(id) on delete cascade,
  base_points int not null default 0,          -- before chips/hits
  captain_player_id uuid references app.players(id),
  chip_multiplier int not null default 1,      -- 1 | 2 | 3
  bench_boost_used boolean not null default false,
  transfer_hits int not null default 0,
  total_points int not null default 0,         -- after everything
  computed_at timestamptz,
  primary key (entry_id, gameweek_id)
);
create index egw_total_idx on app.entry_gameweek_results (total_points desc);

-- ---------- SCORING RULE TABLE (single source of truth) ----------
create table app.scoring_rules (
  key text primary key,
  label text not null,
  points int not null
);
insert into app.scoring_rules (key, label, points) values
  ('appearance',      'مشاركة / Appearance', 1),
  ('goal',            'هدف (لاعب) / Goal (outfield)', 4),
  ('gk_goal',         'هدف (حارس) / Goal (keeper)', 6),
  ('assist',          'صناعة / Assist', 3),
  ('saves_per3',      'كل 3 تصديات / 3 saves', 1),
  ('conceded_per3',   'كل 3 أهداف في مرماه (حارس) / 3 conceded (GK)', -1),
  ('own_goal',        'هدف عكسي / Own goal', 0),
  ('yellow',          'بطاقة صفراء / Yellow card', -2),
  ('red',             'بطاقة حمراء / Red card', -5),
  ('motm',            'مصنف رجل المباراة / MOTM', 3);

-- ---------- updated_at trigger ----------
create or replace function app.touch_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;
create trigger profiles_touch before update on app.profiles
  for each row execute function app.touch_updated_at();

-- ---------- ROW LEVEL SECURITY ----------
alter table app.profiles             enable row level security;
alter table app.real_teams           enable row level security;
alter table app.players              enable row level security;
alter table app.gameweeks            enable row level security;
alter table app.fixtures             enable row level security;
alter table app.entries              enable row level security;
alter table app.squad_players        enable row level security;
alter table app.lineups              enable row level security;
alter table app.lineup_players       enable row level security;
alter table app.transfers            enable row level security;
alter table app.player_gameweek_stats enable row level security;
alter table app.entry_gameweek_results enable row level security;
alter table app.scoring_rules        enable row level security;

-- read: everyone authenticated (game data is public)
create policy real_teams_read on app.real_teams for select to authenticated using (true);
create policy players_read on app.players for select to authenticated using (true);
create policy gameweeks_read on app.gameweeks for select to authenticated using (true);
create policy fixtures_read on app.fixtures for select to authenticated using (true);
create policy stats_read on app.player_gameweek_stats for select to authenticated using (true);
create policy egw_results_read on app.entry_gameweek_results for select to authenticated using (true);
create policy scoring_rules_read on app.scoring_rules for select to authenticated using (true);
create policy profiles_read on app.profiles for select to authenticated using (true);

-- entries: owner reads/writes own
create policy entries_owner on app.entries
  for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy squad_owner on app.squad_players
  for all to authenticated
  using (entry_id in (select id from app.entries where user_id = auth.uid()))
  with check (entry_id in (select id from app.entries where user_id = auth.uid()));

create policy lineups_owner on app.lineups
  for all to authenticated
  using (entry_id in (select id from app.entries where user_id = auth.uid()))
  with check (entry_id in (select id from app.entries where user_id = auth.uid()));

create policy lineup_players_owner on app.lineup_players
  for all to authenticated
  using (lineup_id in (select l.id from app.lineups l join app.entries e on e.id = l.entry_id where e.user_id = auth.uid()))
  with check (lineup_id in (select l.id from app.lineups l join app.entries e on e.id = l.entry_id where e.user_id = auth.uid()));

create policy transfers_owner on app.transfers
  for all to authenticated
  using (entry_id in (select id from app.entries where user_id = auth.uid()))
  with check (entry_id in (select id from app.entries where user_id = auth.uid()));

-- profiles: read all, update own
create policy profiles_update_own on app.profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- admin-only writes (fixtures, gameweeks, teams, players, stats, publish)
create or replace function app.is_admin() returns boolean
language sql stable security definer set search_path = app as $$
  select exists (select 1 from app.profiles where id = auth.uid() and role = 'admin');
$$;

-- (admin policies applied in follow-up migration file 0002)
