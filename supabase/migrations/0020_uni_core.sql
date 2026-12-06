-- =========================================================
-- 0020 — University Fantasy League: core tables
-- =========================================================
-- Separate, additive tables for the new university app (uni_main). The
-- existing KaMSA app keeps using the `app` schema untouched.
--
-- Names are prefixed `uni_` because the public schema already exposes app
-- bridge views such as `players` and `gameweeks`.
--
-- Seed strategy: copy the live clubs/players/gameweeks/fixtures/stats so the
-- new app starts with real data instead of an empty market.

-- ---------- CLUBS (real teams) ----------
create table if not exists public.uni_clubs (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  short_name text not null unique,          -- e.g. B30
  color text,                               -- shirt colour (hex)
  logo_url text,
  created_at timestamptz not null default now()
);

-- ---------- PLAYERS ----------
create table if not exists public.uni_players (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references public.uni_clubs(id) on delete cascade,
  name text not null,
  position text not null check (position in ('GK', 'DEF', 'MID', 'FWD')),
  price numeric(4,1) not null check (price >= 2.0 and price <= 15.0),
  photo_url text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create index if not exists uni_players_club_idx on public.uni_players(club_id);
create index if not exists uni_players_position_idx on public.uni_players(position);

-- ---------- SQUADS ----------
create table if not exists public.uni_squads (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  name text not null,
  bank numeric(6,1) not null default 100.0 check (bank >= 0),
  free_transfers int not null default 1 check (free_transfers between 1 and 5),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.uni_squad_players (
  id uuid primary key default gen_random_uuid(),
  squad_id uuid not null references public.uni_squads(id) on delete cascade,
  player_id uuid not null references public.uni_players(id),
  is_starter boolean not null default false,
  is_captain boolean not null default false,
  is_vice boolean not null default false,
  sub_order int check (sub_order between 1 and 4),
  purchase_price numeric(4,1) not null,
  created_at timestamptz not null default now(),
  unique (squad_id, player_id)
);
create index if not exists uni_squad_players_squad_idx on public.uni_squad_players(squad_id);
-- at most one captain and one vice per squad
create unique index if not exists uni_squad_one_captain
  on public.uni_squad_players(squad_id) where is_captain;
create unique index if not exists uni_squad_one_vice
  on public.uni_squad_players(squad_id) where is_vice;
create unique index if not exists uni_squad_sub_order
  on public.uni_squad_players(squad_id, sub_order) where sub_order is not null;

-- ---------- GAMEWEEKS ----------
create table if not exists public.uni_gameweeks (
  id uuid primary key default gen_random_uuid(),
  number int not null unique check (number > 0),
  deadline timestamptz not null,
  is_finished boolean not null default false,
  is_current boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists uni_gameweeks_deadline_idx on public.uni_gameweeks(deadline);

-- ---------- FIXTURES ----------
create table if not exists public.uni_fixtures (
  id uuid primary key default gen_random_uuid(),
  gameweek_id uuid not null references public.uni_gameweeks(id) on delete cascade,
  home_club_id uuid not null references public.uni_clubs(id),
  away_club_id uuid not null references public.uni_clubs(id),
  kickoff_at timestamptz not null,
  venue text,
  status text not null default 'scheduled'
    check (status in ('scheduled', 'live', 'played', 'postponed', 'cancelled')),
  home_goals int,
  away_goals int,
  created_at timestamptz not null default now()
);
create index if not exists uni_fixtures_gw_idx on public.uni_fixtures(gameweek_id);

-- ---------- PLAYER STATS (per gameweek) ----------
create table if not exists public.uni_player_stats (
  id uuid primary key default gen_random_uuid(),
  gameweek_id uuid not null references public.uni_gameweeks(id) on delete cascade,
  player_id uuid not null references public.uni_players(id) on delete cascade,
  minutes int not null default 0 check (minutes between 0 and 120),
  goals int not null default 0 check (goals >= 0),
  assists int not null default 0 check (assists >= 0),
  clean_sheet boolean not null default false,
  yellow_cards int not null default 0 check (yellow_cards >= 0),
  red_cards int not null default 0 check (red_cards >= 0),
  points int not null default 0,
  created_at timestamptz not null default now(),
  unique (gameweek_id, player_id)
);
create index if not exists uni_player_stats_gw_idx on public.uni_player_stats(gameweek_id);

-- ---------- TRANSFERS ----------
create table if not exists public.uni_transfers (
  id uuid primary key default gen_random_uuid(),
  squad_id uuid not null references public.uni_squads(id) on delete cascade,
  gameweek_id uuid references public.uni_gameweeks(id) on delete set null,
  player_out_id uuid references public.uni_players(id),
  player_in_id uuid not null references public.uni_players(id),
  price_out numeric(4,1),
  price_in numeric(4,1) not null,
  points_hit int not null default 0 check (points_hit >= 0),
  created_at timestamptz not null default now()
);
create index if not exists uni_transfers_squad_idx on public.uni_transfers(squad_id);

-- ---------- LEAGUES ----------
create table if not exists public.uni_leagues (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  code text not null unique,
  is_private boolean not null default true,
  owner_id uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.uni_league_members (
  id uuid primary key default gen_random_uuid(),
  league_id uuid not null references public.uni_leagues(id) on delete cascade,
  squad_id uuid not null references public.uni_squads(id) on delete cascade,
  joined_at timestamptz not null default now(),
  unique (league_id, squad_id)
);
create index if not exists uni_league_members_league_idx on public.uni_league_members(league_id);

-- ---------- updated_at ----------
create or replace function public.uni_touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists uni_squads_touch on public.uni_squads;
create trigger uni_squads_touch
  before update on public.uni_squads
  for each row execute function public.uni_touch_updated_at();

-- ---------- RLS ----------
alter table public.uni_clubs enable row level security;
alter table public.uni_players enable row level security;
alter table public.uni_squads enable row level security;
alter table public.uni_squad_players enable row level security;
alter table public.uni_gameweeks enable row level security;
alter table public.uni_fixtures enable row level security;
alter table public.uni_player_stats enable row level security;
alter table public.uni_transfers enable row level security;
alter table public.uni_leagues enable row level security;
alter table public.uni_league_members enable row level security;

-- game data: readable by every signed-in manager
create policy uni_clubs_read on public.uni_clubs
  for select to authenticated using (true);
create policy uni_players_read on public.uni_players
  for select to authenticated using (true);
create policy uni_gameweeks_read on public.uni_gameweeks
  for select to authenticated using (true);
create policy uni_fixtures_read on public.uni_fixtures
  for select to authenticated using (true);
create policy uni_player_stats_read on public.uni_player_stats
  for select to authenticated using (true);

-- squads: strictly owner-scoped
create policy uni_squads_own on public.uni_squads
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

create policy uni_squad_players_own on public.uni_squad_players
  for all to authenticated
  using (exists (
    select 1 from public.uni_squads s
    where s.id = squad_id and s.user_id = auth.uid()
  ))
  with check (exists (
    select 1 from public.uni_squads s
    where s.id = squad_id and s.user_id = auth.uid()
  ));

create policy uni_transfers_own on public.uni_transfers
  for all to authenticated
  using (exists (
    select 1 from public.uni_squads s
    where s.id = squad_id and s.user_id = auth.uid()
  ))
  with check (exists (
    select 1 from public.uni_squads s
    where s.id = squad_id and s.user_id = auth.uid()
  ));

-- leagues: public read, owner manages
create policy uni_leagues_read on public.uni_leagues
  for select to authenticated using (true);
create policy uni_leagues_insert on public.uni_leagues
  for insert to authenticated with check (owner_id = auth.uid());
create policy uni_leagues_update on public.uni_leagues
  for update to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());
create policy uni_leagues_delete on public.uni_leagues
  for delete to authenticated using (owner_id = auth.uid());

create policy uni_league_members_read on public.uni_league_members
  for select to authenticated using (true);
create policy uni_league_members_join on public.uni_league_members
  for insert to authenticated
  with check (exists (
    select 1 from public.uni_squads s
    where s.id = squad_id and s.user_id = auth.uid()
  ));
create policy uni_league_members_leave on public.uni_league_members
  for delete to authenticated
  using (exists (
    select 1 from public.uni_squads s
    where s.id = squad_id and s.user_id = auth.uid()
  ));

-- admins (same role source as the existing app) can manage game data
create policy uni_clubs_admin on public.uni_clubs
  for all to authenticated using (app.is_admin()) with check (app.is_admin());
create policy uni_players_admin on public.uni_players
  for all to authenticated using (app.is_admin()) with check (app.is_admin());
create policy uni_gameweeks_admin on public.uni_gameweeks
  for all to authenticated using (app.is_admin()) with check (app.is_admin());
create policy uni_fixtures_admin on public.uni_fixtures
  for all to authenticated using (app.is_admin()) with check (app.is_admin());
create policy uni_player_stats_admin on public.uni_player_stats
  for all to authenticated using (app.is_admin()) with check (app.is_admin());

-- ---------- GRANTS ----------
grant select on
  public.uni_clubs, public.uni_players, public.uni_gameweeks,
  public.uni_fixtures, public.uni_player_stats
to authenticated;

grant select, insert, update, delete on
  public.uni_squads, public.uni_squad_players, public.uni_transfers,
  public.uni_leagues, public.uni_league_members
to authenticated;

grant execute on function public.uni_touch_updated_at() to authenticated;

-- ---------- SEED FROM THE LIVE APP ----------
insert into public.uni_clubs (id, name, short_name, color)
select
  rt.id,
  coalesce(nullif(rt.name_en, ''), rt.name),
  rt.short_code,
  case rt.short_code
    when 'B30' then '#BF5520'
    when 'B33' then '#3D5C55'
    when 'B34' then '#8E3B2C'
    when 'B35' then '#77733A'
    else '#1D4630'
  end
from app.real_teams rt
where rt.short_code is not null
on conflict do nothing;

insert into public.uni_players (id, club_id, name, position, price, photo_url, is_active)
select
  p.id,
  p.team_id,
  coalesce(nullif(p.name_en, ''), p.name),
  p.position::text,
  p.price,
  p.photo_url,
  p.status <> 'unavailable'
from app.players p
where p.position::text in ('GK', 'DEF', 'MID', 'FWD')
  and exists (select 1 from app.real_teams rt where rt.id = p.team_id)
on conflict do nothing;

insert into public.uni_gameweeks (id, number, deadline, is_finished)
select g.id, g.number, g.deadline_at, g.is_published
from app.gameweeks g
on conflict do nothing;

insert into public.uni_fixtures
  (id, gameweek_id, home_club_id, away_club_id, kickoff_at, venue, status, home_goals, away_goals)
select
  f.id, f.gameweek_id, f.home_team_id, f.away_team_id, f.kickoff_at,
  f.venue, f.status::text, f.home_goals, f.away_goals
from app.fixtures f
on conflict do nothing;

insert into public.uni_player_stats
  (gameweek_id, player_id, minutes, goals, assists, clean_sheet, yellow_cards, red_cards, points)
select
  f.gameweek_id,
  st.player_id,
  case when st.played then 90 else 0 end,
  st.goals,
  st.assists,
  st.played and st.conceded = 0,
  least(st.yellow_cards, 2),
  least(st.red_cards, 1),
  st.points
from app.player_gameweek_stats st
join app.fixtures f on f.id = st.fixture_id
on conflict do nothing;

-- current gameweek = nearest open deadline, else the latest one
update public.uni_gameweeks g
set is_current = (
  g.number = coalesce(
    (select min(number) from public.uni_gameweeks where deadline >= now()),
    (select max(number) from public.uni_gameweeks)
  )
);

-- a default public league so the Leagues screen has something on day one
insert into public.uni_leagues (name, code, is_private, owner_id)
values ('University League', 'UNI-2026', false, null)
on conflict (code) do nothing;