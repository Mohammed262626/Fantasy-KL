-- =========================================================
-- 0048 — More > Status: player availability + server-side stats
-- =========================================================
-- The "Status" section (inside More) shows the manager's points/rankings,
-- transfers/finance, the gameweek's match days, the gameweek summary, top
-- transfers in/out, the top player of each gameweek, the most valuable teams,
-- the best leagues, injury news and newly added players. Every number is
-- computed here so the app only renders.
--
-- Player availability/news is new: `uni_players` had only `is_active`
-- (retired vs. selectable). `status` drives the shirt badge in the UI
-- (doubtful = amber, unavailable = red) and `news` is the free-text update.

alter table public.uni_players
  add column if not exists status text not null default 'available',
  add column if not exists news text;

alter table public.uni_players
  drop constraint if exists uni_players_status_check;
alter table public.uni_players
  add constraint uni_players_status_check
  check (status in ('available', 'doubtful', 'unavailable'));

-- ---------------------------------------------------------------------------
-- 1. The manager's own line for a gameweek: points, ranks, transfers, finance.
--    Ranks mirror uni_general_standings but bounded to the selected gameweek so
--    picking an older one shows the standings as they stood then.
-- ---------------------------------------------------------------------------
create or replace function public.uni_manager_status(p_gw uuid)
returns table(
  gw_points int,
  gw_rank bigint,
  overall_points int,
  overall_rank bigint,
  total_managers bigint,
  team_id uuid,
  gw_transfers int,
  total_transfers int,
  free_transfers int,
  squad_value numeric,
  bank numeric
)
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  v_squad uuid := public.uni_current_squad();
  v_num int;
begin
  if v_squad is null then return; end if;

  select number into v_num from public.uni_gameweeks where id = p_gw;
  if v_num is null then return; end if;

  return query
  with finished as (
    select id from public.uni_gameweeks where is_finished and number <= v_num
  ),
  per_squad as (
    select s.id as squad_id,
           s.name as team_name,
           coalesce(sum(r.total_points) filter (where f.id is not null), 0)::int
             as o_pts,
           coalesce((
             select r2.total_points from public.uni_squad_results r2
             where r2.squad_id = s.id and r2.gameweek_id = p_gw
           ), 0)::int as g_pts
    from public.uni_squads s
    left join public.uni_squad_results r on r.squad_id = s.id
    left join finished f on f.id = r.gameweek_id
    group by s.id, s.name
  ),
  overall_ranked as (
    select squad_id,
           row_number() over (
             order by o_pts desc, g_pts desc, team_name
           ) as orank
    from per_squad
  ),
  gw_ranked as (
    select squad_id,
           row_number() over (order by pts desc, team_name) as grank
    from (
      select s.id as squad_id, s.name as team_name,
             coalesce(r.total_points, 0)::int as pts
      from public.uni_squads s
      left join public.uni_squad_results r
        on r.squad_id = s.id and r.gameweek_id = p_gw
    ) g
  )
  select
    (select g_pts from per_squad where squad_id = v_squad),
    (select grank from gw_ranked where squad_id = v_squad),
    (select o_pts from per_squad where squad_id = v_squad),
    (select orank from overall_ranked where squad_id = v_squad),
    (select count(*)::bigint from public.uni_squads),
    v_squad,
    (select count(*)::int from public.uni_transfers t
      where t.squad_id = v_squad and t.gameweek_id = p_gw),
    (select count(*)::int from public.uni_transfers t where t.squad_id = v_squad),
    (select s.free_transfers from public.uni_squads s where s.id = v_squad),
    (select coalesce(sum(p.price), 0)
       from public.uni_squad_players sp
       join public.uni_players p on p.id = sp.player_id
      where sp.squad_id = v_squad),
    (select s.bank from public.uni_squads s where s.id = v_squad);
end;
$$;

-- ---------------------------------------------------------------------------
-- 2. Top transfers in / out for a gameweek (p_direction = 'in' | 'out').
-- ---------------------------------------------------------------------------
create or replace function public.uni_gw_transfer_trends(
  p_gw uuid,
  p_direction text,
  p_limit int default 5
)
returns table(
  player_id uuid,
  player_name text,
  pos text,
  club_id uuid,
  club_short text,
  price numeric,
  cnt bigint
)
language sql
stable
security definer
set search_path = public, auth
as $$
  select p.id, p.name, p.position, p.club_id, c.short_name, p.price,
         count(*)::bigint as cnt
  from public.uni_transfers t
  join public.uni_players p
    on p.id = case when p_direction = 'out' then t.player_out_id
                   else t.player_in_id end
  join public.uni_clubs c on c.id = p.club_id
  where t.gameweek_id = p_gw
  group by p.id, p.name, p.position, p.club_id, c.short_name, p.price
  order by count(*) desc, p.name
  limit greatest(coalesce(p_limit, 5), 0);
$$;

-- ---------------------------------------------------------------------------
-- 3. Gameweek summary extras: most selected / most captained / most vice.
-- ---------------------------------------------------------------------------
create or replace function public.uni_gw_hub(p_gw uuid)
returns table(
  kind text,
  player_id uuid,
  player_name text,
  pos text,
  club_id uuid,
  club_short text,
  cnt bigint
)
language sql
stable
security definer
set search_path = public, auth
as $$
  with sel as (
    select player_id, count(distinct squad_id)::bigint as cnt
    from public.uni_squad_picks where gameweek_id = p_gw group by player_id
  ),
  cap as (
    select player_id, count(*)::bigint as cnt
    from public.uni_squad_picks
    where gameweek_id = p_gw and is_captain group by player_id
  ),
  vice as (
    select player_id, count(*)::bigint as cnt
    from public.uni_squad_picks
    where gameweek_id = p_gw and is_vice group by player_id
  ),
  pick as (
    select 'selected'::text as kind, player_id, cnt from sel
    union all select 'captained', player_id, cnt from cap
    union all select 'vice', player_id, cnt from vice
  ),
  best as (
    select distinct on (kind) kind, player_id, cnt
    from pick order by kind, cnt desc
  )
  select b.kind, p.id, p.name, p.position, p.club_id, c.short_name, b.cnt
  from best b
  join public.uni_players p on p.id = b.player_id
  join public.uni_clubs c on c.id = p.club_id;
$$;

-- Transfer count for the whole gameweek (GW summary "Transfers Made").
create or replace function public.uni_gw_transfers_made(p_gw uuid)
returns bigint
language sql
stable
security definer
set search_path = public, auth
as $$
  select count(*)::bigint from public.uni_transfers where gameweek_id = p_gw;
$$;

-- ---------------------------------------------------------------------------
-- 4. Most valuable teams / best leagues.
-- ---------------------------------------------------------------------------
create or replace function public.uni_squad_values(p_limit int default 5)
returns table(rank int, squad_id uuid, team_name text, value numeric)
language sql
stable
security definer
set search_path = public, auth
as $$
  with per_squad as (
    select s.id, s.name, coalesce(sum(p.price), 0) as value
    from public.uni_squads s
    left join public.uni_squad_players sp on sp.squad_id = s.id
    left join public.uni_players p on p.id = sp.player_id
    group by s.id, s.name
  )
  select row_number() over (order by value desc, name)::int, id, name, value
  from per_squad
  order by value desc, name
  limit greatest(coalesce(p_limit, 5), 0);
$$;

create or replace function public.uni_best_leagues(p_limit int default 5)
returns table(rank int, league_id uuid, league_name text, avg_points numeric, members bigint)
language sql
stable
security definer
set search_path = public, auth
as $$
  with finished as (
    select id from public.uni_gameweeks where is_finished
  ),
  member_pts as (
    -- A public league (is_private = false, e.g. 'University League') has every
    -- squad implicitly; a private one only its uni_league_members rows.
    select l.id as league_id, s.id as squad_id,
           coalesce(sum(r.total_points) filter (where f.id is not null), 0)
             as pts
    from public.uni_leagues l
    join public.uni_squads s on (
      not l.is_private
      or exists (select 1 from public.uni_league_members m
                 where m.league_id = l.id and m.squad_id = s.id)
    )
    left join public.uni_squad_results r on r.squad_id = s.id
    left join finished f on f.id = r.gameweek_id
    group by l.id, s.id
  ),
  agg as (
    select l.id, l.name,
           count(mp.squad_id)::bigint as members,
           case when count(mp.squad_id) > 0
                then round(avg(mp.pts)::numeric, 1) else 0 end as avg_points
    from public.uni_leagues l
    left join member_pts mp on mp.league_id = l.id
    group by l.id, l.name
  )
  select row_number() over (order by avg_points desc, name)::int,
         id, name, avg_points, members
  from agg
  order by avg_points desc, name
  limit greatest(coalesce(p_limit, 5), 0);
$$;

-- ---------------------------------------------------------------------------
-- 5. Team of the Week: the best legal XI (1 GK, 3-5 DEF, 2-5 MID, 1-3 FWD)
--    by points, greedy from the gameweek's top scorers.
-- ---------------------------------------------------------------------------
create or replace function public.uni_team_of_week(p_gw uuid)
returns table(
  player_id uuid,
  player_name text,
  pos text,
  club_id uuid,
  club_short text,
  points int,
  slot int
)
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  r record;
  gk int := 0;
  def int := 0;
  mid int := 0;
  fwd int := 0;
  total int := 0;
  s int := 0;
begin
  for r in
    select p.id, p.name, p.position, p.club_id, c.short_name, st.points
    from public.uni_player_stats st
    join public.uni_players p on p.id = st.player_id
    join public.uni_clubs c on c.id = p.club_id
    where st.gameweek_id = p_gw and st.minutes > 0
    order by st.points desc, p.name
  loop
    exit when total >= 11;
    if r.position = 'GK' then
      continue when gk >= 1;
      gk := gk + 1;
    elsif r.position = 'DEF' then
      continue when def >= 5;
      def := def + 1;
    elsif r.position = 'MID' then
      continue when mid >= 5;
      mid := mid + 1;
    else
      continue when fwd >= 3;
      fwd := fwd + 1;
    end if;
    total := total + 1;
    s := s + 1;
    player_id := r.id;
    player_name := r.name;
    pos := r.position;
    club_id := r.club_id;
    club_short := r.short_name;
    points := r.points;
    slot := s;
    return next;
  end loop;
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. Top player of each (recent) finished gameweek.
-- ---------------------------------------------------------------------------
create or replace function public.uni_top_player_by_gameweek(p_limit int default 6)
returns table(
  number int,
  player_id uuid,
  player_name text,
  pos text,
  club_id uuid,
  club_short text,
  points int
)
language sql
stable
security definer
set search_path = public, auth
as $$
  with gws as (
    select id, number from public.uni_gameweeks
    where is_finished
    order by number desc
    limit greatest(coalesce(p_limit, 6), 0)
  ),
  scored as (
    select g.number, p.id, p.name, p.position, p.club_id, c.short_name,
           st.points,
           row_number() over (partition by g.id order by st.points desc, p.name) as rn
    from gws g
    join public.uni_player_stats st on st.gameweek_id = g.id
    join public.uni_players p on p.id = st.player_id
    join public.uni_clubs c on c.id = p.club_id
  )
  select number, id, name, position, club_id, short_name, points
  from scored where rn = 1
  order by number;
$$;

-- ---------------------------------------------------------------------------
-- 7. Match days of a gameweek: how many fixtures and their state.
-- ---------------------------------------------------------------------------
create or replace function public.uni_gameweek_days(p_gw uuid)
returns table(day date, matches int, played int, status text)
language sql
stable
security definer
set search_path = public, auth
as $$
  select (f.kickoff_at at time zone 'UTC')::date as day,
         count(*)::int as matches,
         count(*) filter (where f.status = 'played')::int as played,
         case
           when count(*) filter (where f.status = 'played') = count(*)
             then 'finished'
           when count(*) filter (where f.status = 'played') > 0
             then 'provisional'
           else 'upcoming'
         end as status
  from public.uni_fixtures f
  where f.gameweek_id = p_gw
  group by 1
  order by 1;
$$;

-- ---------------------------------------------------------------------------
-- 8. Injury news / newly added players.
-- ---------------------------------------------------------------------------
create or replace function public.uni_injury_news(p_limit int default 10)
returns table(
  player_id uuid,
  player_name text,
  pos text,
  club_id uuid,
  club_short text,
  status text,
  news text
)
language sql
stable
security definer
set search_path = public, auth
as $$
  select p.id, p.name, p.position, p.club_id, c.short_name, p.status, p.news
  from public.uni_players p
  join public.uni_clubs c on c.id = p.club_id
  where p.is_active
    and (p.status <> 'available'
         or (p.news is not null and btrim(p.news) <> ''))
  order by case p.status
             when 'unavailable' then 0
             when 'doubtful' then 1
             else 2 end,
           p.name
  limit greatest(coalesce(p_limit, 10), 0);
$$;

create or replace function public.uni_new_players(p_limit int default 8)
returns table(
  player_id uuid,
  player_name text,
  pos text,
  club_id uuid,
  club_short text,
  price numeric
)
language sql
stable
security definer
set search_path = public, auth
as $$
  select p.id, p.name, p.position, p.club_id, c.short_name, p.price
  from public.uni_players p
  join public.uni_clubs c on c.id = p.club_id
  where p.is_active
  order by p.created_at desc, p.name
  limit greatest(coalesce(p_limit, 8), 0);
$$;

-- ---------------------------------------------------------------------------
-- grants: authenticated only (the app is always signed in).
-- ---------------------------------------------------------------------------
do $$
declare
  f text;
begin
  foreach f in array array[
    'uni_manager_status(uuid)',
    'uni_gw_transfer_trends(uuid,text,int)',
    'uni_gw_hub(uuid)',
    'uni_gw_transfers_made(uuid)',
    'uni_squad_values(int)',
    'uni_best_leagues(int)',
    'uni_team_of_week(uuid)',
    'uni_top_player_by_gameweek(int)',
    'uni_gameweek_days(uuid)',
    'uni_injury_news(int)',
    'uni_new_players(int)'
  ]
  loop
    execute format('revoke all on function public.%s from public', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end;
$$;
