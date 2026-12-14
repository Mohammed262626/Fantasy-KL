-- 0062 — Cache the recompute-heavy public read models.
--
-- The university app asks a handful of aggregate RPCs on almost every screen
-- (standings, gameweek summary, team of the week, squad values, best leagues).
-- Each one rescans the same rows on every call. We cache its result in a small
-- table with a short TTL, so a repeat request is answered from the cache, and
-- we clear the cache whenever the underlying rows change — so a cached answer
-- is never stale past the next write.
--
-- This is the Postgres-native equivalent of a Redis read cache: the database is
-- the only component both PostgREST and the app can reach in this stack (there
-- is no Redis service here), so the cache lives next to the data it serves.
--
-- Nothing about the public API changes: same function names, same arguments,
-- same return shapes, same grants. Callers keep calling as before.

-- ---------------------------------------------------------------------------
-- 1. The cache table + helpers.
-- ---------------------------------------------------------------------------
create table if not exists app.uni_cache (
  key        text primary key,
  value      jsonb not null,
  expires_at timestamptz not null
);
create index if not exists uni_cache_expires_idx on app.uni_cache(expires_at);

revoke all on app.uni_cache from anon, authenticated;

create or replace function app.uni_cache_get(p_key text)
returns jsonb
language sql
stable
security definer
set search_path = app, public
as $$
  select value from app.uni_cache where key = p_key and expires_at > now();
$$;

create or replace function app.uni_cache_put(
  p_key text, p_value jsonb, p_ttl integer default 60)
returns void
language sql
volatile
security definer
set search_path = app, public
as $$
  insert into app.uni_cache(key, value, expires_at)
  values (p_key, p_value, now() + make_interval(secs => greatest(p_ttl, 1)))
  on conflict (key) do update
     set value = excluded.value, expires_at = excluded.expires_at;
$$;

create or replace function app.uni_cache_clear()
returns void
language sql
volatile
security definer
set search_path = app, public
as $$
  delete from app.uni_cache where key is not null;
$$;

revoke all on function app.uni_cache_get(text) from anon, authenticated;
revoke all on function app.uni_cache_put(text, jsonb, integer) from anon, authenticated;
revoke all on function app.uni_cache_clear() from anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Wrap the heavy read models: cache first, recompute on a miss.
--    The original body is kept, renamed to *_uncached and hidden from the API.
-- ---------------------------------------------------------------------------

-- ---- uni_general_standings() ---------------------------------------------
alter function public.uni_general_standings() rename to uni_general_standings_uncached;
revoke all on function public.uni_general_standings_uncached()
  from anon, authenticated, service_role;

create or replace function public.uni_general_standings()
returns table(rank integer, rank_change integer, squad_id uuid, team_name text,
              gw_points integer, total_points integer)
language plpgsql
security definer
set search_path = public, app
as $$
declare
  v jsonb;
begin
  v := app.uni_cache_get('std:general');
  if v is null then
    select coalesce(jsonb_agg(to_jsonb(t)), '[]'::jsonb) into v
      from public.uni_general_standings_uncached() t;
    perform app.uni_cache_put('std:general', v, 60);
  end if;
  return query
    select (x.rank)::integer, (x.rank_change)::integer, (x.squad_id)::uuid,
           (x.team_name)::text, (x.gw_points)::integer, (x.total_points)::integer
      from jsonb_to_recordset(v)
        as x(rank integer, rank_change integer, squad_id uuid, team_name text,
             gw_points integer, total_points integer);
end;
$$;
grant execute on function public.uni_general_standings()
  to anon, authenticated, service_role;

-- ---- uni_batch_standings(text) -------------------------------------------
alter function public.uni_batch_standings(text) rename to uni_batch_standings_uncached;
revoke all on function public.uni_batch_standings_uncached(text)
  from anon, authenticated, service_role;

create or replace function public.uni_batch_standings(p_batch text)
returns table(rank integer, rank_change integer, squad_id uuid, team_name text,
              gw_points integer, total_points integer)
language plpgsql
security definer
set search_path = public, app
as $$
declare
  v jsonb;
  k text := 'std:batch:' || coalesce(p_batch, '');
begin
  v := app.uni_cache_get(k);
  if v is null then
    select coalesce(jsonb_agg(to_jsonb(t)), '[]'::jsonb) into v
      from public.uni_batch_standings_uncached(p_batch) t;
    perform app.uni_cache_put(k, v, 60);
  end if;
  return query
    select (x.rank)::integer, (x.rank_change)::integer, (x.squad_id)::uuid,
           (x.team_name)::text, (x.gw_points)::integer, (x.total_points)::integer
      from jsonb_to_recordset(v)
        as x(rank integer, rank_change integer, squad_id uuid, team_name text,
             gw_points integer, total_points integer);
end;
$$;
grant execute on function public.uni_batch_standings(text)
  to anon, authenticated, service_role;

-- ---- uni_gw_summary(uuid) ------------------------------------------------
alter function public.uni_gw_summary(uuid) rename to uni_gw_summary_uncached;
revoke all on function public.uni_gw_summary_uncached(uuid)
  from anon, authenticated, service_role;

create or replace function public.uni_gw_summary(p_gw uuid)
returns table(managers bigint, avg_points numeric, top_points integer)
language plpgsql
security definer
set search_path = public, app
as $$
declare
  v jsonb;
  k text := 'gw:sum:' || p_gw::text;
begin
  v := app.uni_cache_get(k);
  if v is null then
    select coalesce(jsonb_agg(to_jsonb(t)), '[]'::jsonb) into v
      from public.uni_gw_summary_uncached(p_gw) t;
    perform app.uni_cache_put(k, v, 60);
  end if;
  return query
    select (x.managers)::bigint, (x.avg_points)::numeric, (x.top_points)::integer
      from jsonb_to_recordset(v)
        as x(managers bigint, avg_points numeric, top_points integer);
end;
$$;
grant execute on function public.uni_gw_summary(uuid)
  to anon, authenticated, service_role;

-- ---- uni_team_of_week(uuid) ----------------------------------------------
alter function public.uni_team_of_week(uuid) rename to uni_team_of_week_uncached;
revoke all on function public.uni_team_of_week_uncached(uuid)
  from anon, authenticated, service_role;

create or replace function public.uni_team_of_week(p_gw uuid)
returns table(player_id uuid, player_name text, pos text, club_id uuid,
              club_short text, points integer, slot integer)
language plpgsql
security definer
set search_path = public, app
as $$
declare
  v jsonb;
  k text := 'gw:tow:' || p_gw::text;
begin
  v := app.uni_cache_get(k);
  if v is null then
    select coalesce(jsonb_agg(to_jsonb(t)), '[]'::jsonb) into v
      from public.uni_team_of_week_uncached(p_gw) t;
    perform app.uni_cache_put(k, v, 60);
  end if;
  return query
    select (x.player_id)::uuid, (x.player_name)::text, (x.pos)::text,
           (x.club_id)::uuid, (x.club_short)::text, (x.points)::integer,
           (x.slot)::integer
      from jsonb_to_recordset(v)
        as x(player_id uuid, player_name text, pos text, club_id uuid,
             club_short text, points integer, slot integer);
end;
$$;
grant execute on function public.uni_team_of_week(uuid)
  to anon, authenticated, service_role;

-- ---- uni_squad_values(integer) -------------------------------------------
alter function public.uni_squad_values(integer) rename to uni_squad_values_uncached;
revoke all on function public.uni_squad_values_uncached(integer)
  from anon, authenticated, service_role;

create or replace function public.uni_squad_values(p_limit integer default 5)
returns table(rank integer, squad_id uuid, team_name text, value numeric)
language plpgsql
security definer
set search_path = public, app
as $$
declare
  v jsonb;
  k text := 'std:values:' || p_limit::text;
begin
  v := app.uni_cache_get(k);
  if v is null then
    select coalesce(jsonb_agg(to_jsonb(t)), '[]'::jsonb) into v
      from public.uni_squad_values_uncached(p_limit) t;
    perform app.uni_cache_put(k, v, 60);
  end if;
  return query
    select (x.rank)::integer, (x.squad_id)::uuid, (x.team_name)::text,
           (x.value)::numeric
      from jsonb_to_recordset(v)
        as x(rank integer, squad_id uuid, team_name text, value numeric);
end;
$$;
grant execute on function public.uni_squad_values(integer)
  to anon, authenticated, service_role;

-- ---- uni_best_leagues(integer) -------------------------------------------
alter function public.uni_best_leagues(integer) rename to uni_best_leagues_uncached;
revoke all on function public.uni_best_leagues_uncached(integer)
  from anon, authenticated, service_role;

create or replace function public.uni_best_leagues(p_limit integer default 5)
returns table(rank integer, league_id uuid, league_name text, avg_points numeric,
              members bigint)
language plpgsql
security definer
set search_path = public, app
as $$
declare
  v jsonb;
  k text := 'lg:best:' || p_limit::text;
begin
  v := app.uni_cache_get(k);
  if v is null then
    select coalesce(jsonb_agg(to_jsonb(t)), '[]'::jsonb) into v
      from public.uni_best_leagues_uncached(p_limit) t;
    perform app.uni_cache_put(k, v, 60);
  end if;
  return query
    select (x.rank)::integer, (x.league_id)::uuid, (x.league_name)::text,
           (x.avg_points)::numeric, (x.members)::bigint
      from jsonb_to_recordset(v)
        as x(rank integer, league_id uuid, league_name text, avg_points numeric,
             members bigint);
end;
$$;
grant execute on function public.uni_best_leagues(integer)
  to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 3. Invalidate on write: any change to the rows behind these read models
--    drops the cache, so the next read recomputes and re-caches.
-- ---------------------------------------------------------------------------
create or replace function app.uni_cache_bust()
returns trigger
language plpgsql
security definer
set search_path = app, public
as $$
begin
  delete from app.uni_cache where key is not null;
  return null;
end;
$$;

do $$
declare
  t text;
begin
  foreach t in array array[
    'uni_squad_results', 'uni_squad_players', 'uni_transfers',
    'uni_player_stats', 'uni_players', 'uni_gameweeks'
  ]
  loop
    execute format(
      'drop trigger if exists uni_cache_bust on public.%I', t);
    execute format(
      'create trigger uni_cache_bust after insert or update or delete '
      'on public.%I for each statement execute function app.uni_cache_bust()',
      t);
  end loop;
end $$;
