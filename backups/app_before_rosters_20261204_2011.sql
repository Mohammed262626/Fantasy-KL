--
-- PostgreSQL database dump
--

\restrict cCQEmGv4OsKNQhm4MPkHxoz5s7DejAmA0x6y99cUqRK2QcBmbM6id1KjAql440R

-- Dumped from database version 17.12
-- Dumped by pg_dump version 17.12

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: app; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA app;


--
-- Name: chip_type; Type: TYPE; Schema: app; Owner: -
--

CREATE TYPE app.chip_type AS ENUM (
    'wildcard',
    'bench_boost',
    'triple_captain',
    'free_hit'
);


--
-- Name: fixture_status; Type: TYPE; Schema: app; Owner: -
--

CREATE TYPE app.fixture_status AS ENUM (
    'scheduled',
    'live',
    'played',
    'postponed',
    'cancelled'
);


--
-- Name: player_status; Type: TYPE; Schema: app; Owner: -
--

CREATE TYPE app.player_status AS ENUM (
    'available',
    'injured',
    'suspended',
    'unavailable'
);


--
-- Name: position; Type: TYPE; Schema: app; Owner: -
--

CREATE TYPE app."position" AS ENUM (
    'GK',
    'OUT',
    'DEF',
    'MID',
    'FWD'
);


--
-- Name: user_role; Type: TYPE; Schema: app; Owner: -
--

CREATE TYPE app.user_role AS ENUM (
    'manager',
    'admin'
);


--
-- Name: admin_save_stats(uuid, jsonb); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.admin_save_stats(p_fixture_id uuid, p_stats jsonb) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'app', 'public'
    AS $$
declare
  v_row jsonb;
  v_count int := 0;
begin
  if not app.is_admin() then
    raise exception 'admin_only';
  end if;
  if not exists (select 1 from app.fixtures where id = p_fixture_id) then
    raise exception 'fixture_not_found';
  end if;
  if p_stats is null or jsonb_typeof(p_stats) <> 'array' then
    raise exception 'invalid_stats';
  end if;

  for v_row in select * from jsonb_array_elements(p_stats) loop
    if (v_row->>'player_id') is null then
      continue;
    end if;
    insert into app.player_gameweek_stats (
      fixture_id, player_id, played, was_starter, goals, own_goals,
      assists, saves, conceded, yellow_cards, red_cards, motm
    ) values (
      p_fixture_id,
      (v_row->>'player_id')::uuid,
      coalesce((v_row->>'played')::bool, false),
      coalesce((v_row->>'was_starter')::bool, false),
      coalesce((v_row->>'goals')::int, 0),
      coalesce((v_row->>'own_goals')::int, 0),
      coalesce((v_row->>'assists')::int, 0),
      coalesce((v_row->>'saves')::int, 0),
      coalesce((v_row->>'conceded')::int, 0),
      coalesce((v_row->>'yellow_cards')::int, 0),
      coalesce((v_row->>'red_cards')::int, 0),
      coalesce((v_row->>'motm')::bool, false)
    )
    on conflict (fixture_id, player_id) do update set
      played = excluded.played,
      was_starter = excluded.was_starter,
      goals = excluded.goals,
      own_goals = excluded.own_goals,
      assists = excluded.assists,
      saves = excluded.saves,
      conceded = excluded.conceded,
      yellow_cards = excluded.yellow_cards,
      red_cards = excluded.red_cards,
      motm = excluded.motm;
    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$$;


--
-- Name: apply_transfers(jsonb, app.chip_type, uuid, uuid); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.apply_transfers(p_transfers jsonb, p_chip app.chip_type DEFAULT NULL::app.chip_type, p_batch_id uuid DEFAULT NULL::uuid, p_gameweek_id uuid DEFAULT NULL::uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'app'
    AS $$
declare
  v_entry app.entries;
  v_gw app.gameweeks;
  v_pair jsonb;
  v_out_id uuid;
  v_in_id uuid;
  v_out app.players;
  v_in app.players;
  v_purchase numeric;
  v_work uuid[];
  v_orig uuid[];
  v_seen uuid[] := '{}';
  v_kept numeric;
  v_out_cost numeric := 0;
  v_buy_total numeric := 0;
  v_sell_total numeric := 0;
  v_sell numeric;
  v_team_id uuid;
  v_team_count int;
  v_gk int;
  v_def int;
  v_mid int;
  v_fwd int;
  v_bank int;
  v_used int;
  v_effective int;
  v_hit_setting int;
  v_hit_points int;
  v_lineup_id uuid;
  v_counterpart_id uuid;
  v_new_id uuid;
  v_chip app.chip_type;
  v_dup int;
  v_result jsonb := '[]'::jsonb;
begin
  select * into v_entry from app.entries where user_id = auth.uid();
  if v_entry is null then raise exception 'no_fantasy_entry'; end if;

  if p_gameweek_id is not null then
    select * into v_gw from app.gameweeks where id = p_gameweek_id;
  else
    select * into v_gw from app.gameweeks where deadline_at > now() order by number limit 1;
  end if;
  if v_gw is null then raise exception 'no_open_gameweek'; end if;
  if v_gw.deadline_at <= now() or v_gw.is_published then raise exception 'deadline_passed'; end if;

  if p_batch_id is not null then
    select count(*) into v_dup from app.transfers
     where entry_id = v_entry.id and batch_id = p_batch_id;
    if v_dup > 0 then
      return jsonb_build_object(
        'ok', true,
        'duplicate', true,
        'gameweek', v_gw.number,
        'hits', (select coalesce(sum(points_hit), 0) from app.transfers
                  where entry_id = v_entry.id and gameweek_id = v_gw.id)
      );
    end if;
  end if;

  if p_transfers is null or jsonb_typeof(p_transfers) <> 'array' or jsonb_array_length(p_transfers) = 0 then
    raise exception 'no_transfers';
  end if;

  select coalesce(array_agg(player_id), '{}') into v_orig
    from app.squad_players where entry_id = v_entry.id;
  if array_length(v_orig, 1) is null or array_length(v_orig, 1) <> 15 then
    raise exception 'squad_incomplete';
  end if;
  v_work := v_orig;

  select id into v_lineup_id from app.lineups
   where entry_id = v_entry.id and gameweek_id = v_gw.id limit 1;
  v_chip := coalesce(p_chip, (select chip from app.lineups where id = v_lineup_id));

  if v_chip is not null then
    if exists (
      select 1 from app.lineups l
      join app.gameweeks g on g.id = l.gameweek_id
      where l.entry_id = v_entry.id and l.chip = v_chip and g.number < v_gw.number
    ) then
      raise exception 'chip already used this season';
    end if;
  end if;

  select coalesce((value #>> '{}')::int, 4) into v_hit_setting
    from app.settings where key = 'transfer_hit';
  v_hit_setting := coalesce(v_hit_setting, 4);

  select coalesce(sum(purchased_price), 0) into v_kept
    from app.squad_players where entry_id = v_entry.id;

  -- pass 1: validate the batch against the final state and price drift
  for v_pair in select * from jsonb_array_elements(p_transfers) loop
    v_out_id := nullif(v_pair->>'out', '')::uuid;
    v_in_id := nullif(v_pair->>'in', '')::uuid;
    if v_out_id is null or v_in_id is null or v_out_id = v_in_id then
      raise exception 'invalid_transfer';
    end if;
    if v_out_id = any(v_seen) or v_in_id = any(v_seen) then
      raise exception 'invalid_transfer';
    end if;
    v_seen := v_seen || v_out_id || v_in_id;

    if not (v_out_id = any(v_work)) then raise exception 'player_out_not_in_squad'; end if;
    if v_in_id = any(v_work) then raise exception 'player_already_in_squad'; end if;

    select * into v_out from app.players where id = v_out_id;
    select * into v_in from app.players where id = v_in_id;
    if v_out is null or v_in is null then raise exception 'player_not_found'; end if;
    if v_in.status = 'unavailable' then raise exception 'player_unavailable'; end if;
    if v_out.position <> v_in.position then raise exception 'position_mismatch'; end if;

    select purchased_price into v_purchase from app.squad_players
     where entry_id = v_entry.id and player_id = v_out_id;
    v_sell := app.sell_price(v_purchase, v_out.price);

    if v_pair ? 'expected_buy_price'
       and abs(v_in.price - (v_pair->>'expected_buy_price')::numeric) > 0.05 then
      raise exception 'price_changed';
    end if;
    if v_pair ? 'expected_sell_price'
       and abs(v_sell - (v_pair->>'expected_sell_price')::numeric) > 0.05 then
      raise exception 'price_changed';
    end if;

    v_kept := v_kept - v_purchase;
    v_out_cost := v_out_cost + v_purchase;
    v_buy_total := v_buy_total + v_in.price;
    v_sell_total := v_sell_total + v_sell;

    v_work := array_remove(v_work, v_out_id);
    v_work := array_append(v_work, v_in_id);

    v_result := v_result || jsonb_build_object(
      'out', v_out_id, 'in', v_in_id, 'sell', v_sell, 'buy', v_in.price
    );
  end loop;

  -- budget: money spent on kept players + new players must fit 100m,
  -- credited with the profit/loss of the players sold this batch
  if v_kept + v_buy_total > 100.0 + (v_sell_total - v_out_cost) + 0.001 then
    raise exception 'not_enough_budget';
  end if;

  -- final squad shape
  select count(*) filter (where position = 'GK'),
         count(*) filter (where position = 'DEF'),
         count(*) filter (where position = 'MID'),
         count(*) filter (where position = 'FWD')
    into v_gk, v_def, v_mid, v_fwd
    from app.players where id = any(v_work);
  if v_gk <> 2 or v_def <> 5 or v_mid <> 5 or v_fwd <> 3 then
    raise exception 'position_quota_reached';
  end if;

  for v_team_id, v_team_count in
    select p.team_id, count(*) from app.players p
     where p.id = any(v_work) group by p.team_id
  loop
    if v_team_count > 3 then raise exception 'max_3_per_team'; end if;
  end loop;

  -- pass 2: apply
  v_bank := coalesce(v_entry.free_transfers_bank, 1);

  for v_pair in select * from jsonb_array_elements(p_transfers) loop
    v_out_id := (v_pair->>'out')::uuid;
    v_in_id := (v_pair->>'in')::uuid;

    select * into v_out from app.players where id = v_out_id;
    select * into v_in from app.players where id = v_in_id;
    select purchased_price into v_purchase from app.squad_players
     where entry_id = v_entry.id and player_id = v_out_id;
    v_sell := app.sell_price(v_purchase, v_out.price);

    delete from app.squad_players where entry_id = v_entry.id and player_id = v_out_id;
    insert into app.squad_players(entry_id, player_id, purchased_price, purchased_gw)
    values (v_entry.id, v_in_id, v_in.price, v_gw.number);

    if v_lineup_id is not null then
      update app.lineup_players set player_id = v_in_id
       where lineup_id = v_lineup_id and player_id = v_out_id;
      update app.lineups set
        captain_player_id = case when captain_player_id = v_out_id then v_in_id else captain_player_id end,
        vice_player_id = case when vice_player_id = v_out_id then v_in_id else vice_player_id end
       where id = v_lineup_id;
    end if;

    -- buying back a player sold earlier in this GW cancels both transfers
    select id into v_counterpart_id from app.transfers
     where entry_id = v_entry.id and gameweek_id = v_gw.id
       and player_in = v_out_id and player_out = v_in_id and reversed_by is null
     order by created_at desc limit 1;

    insert into app.transfers(
      entry_id, gameweek_id, player_in, player_out, points_hit,
      batch_id, buy_price, sell_price, hit
    ) values (
      v_entry.id, v_gw.id, v_in_id, v_out_id, 0,
      p_batch_id, v_in.price, v_sell, 0
    ) returning id into v_new_id;

    if v_counterpart_id is not null then
      update app.transfers set reversed_by = v_new_id where id = v_counterpart_id;
      update app.transfers set reversed_by = v_counterpart_id where id = v_new_id;
    end if;
  end loop;

  select count(*) into v_used from app.transfers
   where entry_id = v_entry.id and gameweek_id = v_gw.id and reversed_by is null;
  v_effective := v_used;
  if v_chip in ('wildcard', 'free_hit') then
    v_hit_points := 0;
  else
    v_hit_points := greatest(0, v_effective - v_bank) * v_hit_setting;
  end if;

  if v_chip is not null then
    update app.entries set
      chip_wildcard_gw = case when v_chip = 'wildcard' and chip_wildcard_gw is null then v_gw.number else chip_wildcard_gw end,
      chip_bench_boost_gw = case when v_chip = 'bench_boost' and chip_bench_boost_gw is null then v_gw.number else chip_bench_boost_gw end,
      chip_triple_captain_gw = case when v_chip = 'triple_captain' and chip_triple_captain_gw is null then v_gw.number else chip_triple_captain_gw end,
      chip_free_hit_gw = case when v_chip = 'free_hit' and chip_free_hit_gw is null then v_gw.number else chip_free_hit_gw end
    where id = v_entry.id;
    if v_lineup_id is not null then
      update app.lineups set chip = v_chip where id = v_lineup_id;
    end if;
  end if;

  -- normalize hit distribution: free bank covers the first transfers
  with ranked as (
    select id, row_number() over (order by seq) rn
    from app.transfers
    where entry_id = v_entry.id and gameweek_id = v_gw.id and reversed_by is null
  )
  update app.transfers t
     set points_hit = case when v_hit_points = 0 then 0
                           when r.rn > v_bank then v_hit_setting else 0 end
    from ranked r
   where t.id = r.id;
  update app.transfers set points_hit = 0
   where entry_id = v_entry.id and gameweek_id = v_gw.id and reversed_by is not null;

  return jsonb_build_object(
    'ok', true,
    'duplicate', false,
    'gameweek', v_gw.number,
    'transfers', v_result,
    'hits', v_hit_points,
    'used', v_effective,
    'bank', v_bank,
    'free_left', greatest(0, v_bank - v_effective),
    'chip', v_chip
  );
end;
$$;


--
-- Name: check_lineup_lock(uuid, uuid); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.check_lineup_lock(p_gameweek_id uuid, p_entry_id uuid) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'app'
    AS $$
declare
  v_deadline timestamptz;
  v_published boolean;
begin
  select deadline_at, is_published into v_deadline, v_published
  from app.gameweeks where id = p_gameweek_id;

  if v_published then
    return false; -- results published, lock forever
  end if;
  return now() < v_deadline;
end;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: entries; Type: TABLE; Schema: app; Owner: -
--

CREATE TABLE app.entries (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    name text DEFAULT 'فريقي'::text NOT NULL,
    total_points integer DEFAULT 0 NOT NULL,
    free_transfers_bank integer DEFAULT 1 NOT NULL,
    chip_wildcard_gw integer,
    chip_bench_boost_gw integer,
    chip_triple_captain_gw integer,
    joined_gw integer,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    chip_free_hit_gw integer,
    CONSTRAINT entries_free_transfers_bank_check CHECK (((free_transfers_bank >= 1) AND (free_transfers_bank <= 5)))
);


--
-- Name: create_my_entry(text); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.create_my_entry(p_name text) RETURNS app.entries
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'app'
    AS $$
declare
  v_entry app.entries;
  v_current_gw int;
begin
  if exists (select 1 from app.entries where user_id = auth.uid()) then
    raise exception 'entry already exists';
  end if;
  select max(number) into v_current_gw from app.gameweeks;
  insert into app.entries (user_id, name, joined_gw, free_transfers_bank)
  values (auth.uid(), p_name, coalesce(v_current_gw, 0), 1)
  returning * into v_entry;
  return v_entry;
end;
$$;


--
-- Name: get_gameweek_ranking(uuid); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.get_gameweek_ranking(p_gameweek_id uuid) RETURNS TABLE(entry_id uuid, username text, team_name text, gw_points integer, gw_rank bigint)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'app'
    AS $$
  select
    r.entry_id,
    pr.username,
    e.name,
    r.total_points,
    rank() over (order by r.total_points desc)
  from app.entry_gameweek_results r
  join app.entries e on e.id = r.entry_id
  join app.profiles pr on pr.id = e.user_id
  where r.gameweek_id = p_gameweek_id;
$$;


--
-- Name: handle_new_user(); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.handle_new_user() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'app', 'public'
    AS $$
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


--
-- Name: is_admin(); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.is_admin() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'app'
    AS $$
  select exists (select 1 from app.profiles where id = auth.uid() and role = 'admin');
$$;


--
-- Name: register_device_token(text, text); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.register_device_token(p_token text, p_platform text DEFAULT 'android'::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'app', 'public'
    AS $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if p_token is null or length(trim(p_token)) < 20 then
    raise exception 'invalid_token';
  end if;

  insert into app.device_tokens (user_id, token, platform)
  values (v_uid, trim(p_token), coalesce(nullif(p_platform, ''), 'android'))
  on conflict (token) do update set
    user_id = excluded.user_id,
    platform = excluded.platform,
    updated_at = now();
end;
$$;


--
-- Name: sell_price(numeric, numeric); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.sell_price(p_purchase numeric, p_now numeric) RETURNS numeric
    LANGUAGE sql IMMUTABLE
    AS $$
  select greatest(
    0.0,
    floor(
      (
        case when p_now > p_purchase
             then p_purchase + (p_now - p_purchase) / 2.0
             else p_now
        end
      ) * 10
    ) / 10
  )::numeric(4,1);
$$;


--
-- Name: squad_players; Type: TABLE; Schema: app; Owner: -
--

CREATE TABLE app.squad_players (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    entry_id uuid NOT NULL,
    player_id uuid NOT NULL,
    purchased_price numeric(4,1) NOT NULL,
    purchased_gw integer NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: squad_add_player(uuid); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.squad_add_player(p_player_id uuid) RETURNS app.squad_players
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'app'
    AS $$
declare
  v_entry app.entries;
  v_player app.players;
  v_total int;
  v_pos_count int;
  v_pos_cap int;
  v_team_count int;
  v_spent numeric;
  v_current_gw int;
  v_result app.squad_players;
begin
  select * into v_entry from app.entries where user_id = auth.uid();
  if v_entry is null then raise exception 'no_fantasy_entry'; end if;

  if not exists (select 1 from app.gameweeks where deadline_at > now()) then
    raise exception 'deadline_passed';
  end if;

  select * into v_player from app.players where id = p_player_id;
  if v_player is null then raise exception 'player_not_found'; end if;
  if v_player.status = 'unavailable' then raise exception 'player_unavailable'; end if;

  select count(*) into v_total from app.squad_players where entry_id = v_entry.id;
  if v_total >= 15 then raise exception 'squad_full'; end if;

  if exists (select 1 from app.squad_players where entry_id = v_entry.id and player_id = p_player_id) then
    raise exception 'player_already_in_squad';
  end if;

  v_pos_cap := case v_player.position
                 when 'GK' then 2
                 when 'DEF' then 5
                 when 'MID' then 5
                 when 'FWD' then 3
                 else 15
               end;

  select count(*) into v_pos_count
    from app.squad_players sp
    join app.players p on p.id = sp.player_id
   where sp.entry_id = v_entry.id and p.position = v_player.position;
  if v_pos_count >= v_pos_cap then raise exception 'position_quota_reached'; end if;

  select count(*) into v_team_count
    from app.squad_players sp
    join app.players p on p.id = sp.player_id
   where sp.entry_id = v_entry.id and p.team_id = v_player.team_id;
  if v_team_count >= 3 then raise exception 'max_3_per_team'; end if;

  select coalesce(sum(purchased_price), 0) into v_spent
    from app.squad_players where entry_id = v_entry.id;
  if v_spent + v_player.price > 100.0 then raise exception 'not_enough_budget'; end if;

  select number into v_current_gw
    from app.gameweeks
   where deadline_at > now()
   order by number
   limit 1;

  insert into app.squad_players(entry_id, player_id, purchased_price, purchased_gw)
  values (v_entry.id, p_player_id, v_player.price, coalesce(v_current_gw, 0))
  returning * into v_result;
  return v_result;
end;
$$;


--
-- Name: squad_remove_player(uuid); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.squad_remove_player(p_player_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'app'
    AS $$
begin
  if not exists (select 1 from app.gameweeks where deadline_at > now()) then
    raise exception 'deadline_passed';
  end if;
  delete from app.squad_players sp
  where sp.player_id = p_player_id
    and sp.entry_id in (select id from app.entries where user_id = auth.uid());
end;
$$;


--
-- Name: touch_updated_at(); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.touch_updated_at() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
begin
  new.updated_at = now();
  return new;
end;
$$;


--
-- Name: unregister_device_token(text); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.unregister_device_token(p_token text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'app', 'public'
    AS $$
begin
  -- a token may only be removed by its owner
  delete from app.device_tokens
  where token = trim(p_token) and user_id = auth.uid();
end;
$$;


--
-- Name: unregister_my_devices(); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.unregister_my_devices() RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'app', 'public'
    AS $$
begin
  delete from app.device_tokens where user_id = auth.uid();
end;
$$;


--
-- Name: lineups; Type: TABLE; Schema: app; Owner: -
--

CREATE TABLE app.lineups (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    entry_id uuid NOT NULL,
    gameweek_id uuid NOT NULL,
    captain_player_id uuid NOT NULL,
    vice_player_id uuid,
    chip app.chip_type,
    on_time boolean DEFAULT true NOT NULL,
    computed_points integer,
    points_applied boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: validate_and_save_lineup(uuid, uuid, uuid, app.chip_type, uuid[], uuid[]); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.validate_and_save_lineup(p_gameweek_id uuid, p_captain uuid, p_vice uuid, p_chip app.chip_type, p_starters uuid[], p_bench uuid[]) RETURNS app.lineups
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'app'
    AS $$
declare
  v_entry app.entries;
  v_lineup app.lineups;
  v_chip_conflict int;
  v_squad int;
  v_gk int;
  v_def int;
  v_mid int;
  v_fwd int;
  v_union int;
  v_gw_number int;
begin
  select * into v_entry from app.entries where user_id = auth.uid();
  if v_entry is null then raise exception 'no fantasy entry'; end if;

  if not app.check_lineup_lock(p_gameweek_id, v_entry.id) then
    raise exception 'lineup locked for this gameweek';
  end if;

  select count(*) into v_squad from app.squad_players where entry_id = v_entry.id;
  if v_squad <> 15 then
    raise exception 'squad_incomplete';
  end if;

  if coalesce(array_length(p_starters, 1), 0) <> 11 then
    raise exception 'must start exactly 11 players';
  end if;
  if coalesce(array_length(p_bench, 1), 0) <> 4 then
    raise exception 'bench must be 4 players';
  end if;

  select count(distinct x) into v_union
    from unnest(p_starters || p_bench) x;

  if v_union <> 15 then
    raise exception 'lineup must use your 15 players';
  end if;
  if exists (
    select 1 from unnest(p_starters || p_bench) x
     where not exists (
       select 1 from app.squad_players sp
        where sp.entry_id = v_entry.id and sp.player_id = x
     )
  ) then
    raise exception 'lineup must use your 15 players';
  end if;

  select count(*) filter (where p.position = 'GK'),
         count(*) filter (where p.position = 'DEF'),
         count(*) filter (where p.position = 'MID'),
         count(*) filter (where p.position = 'FWD')
    into v_gk, v_def, v_mid, v_fwd
    from app.players p
   where p.id = any(p_starters);

  if v_gk <> 1 or v_def < 3 or v_def > 5 or v_mid < 2 or v_mid > 5 or v_fwd < 1 or v_fwd > 3 then
    raise exception 'invalid starting formation';
  end if;

  if not (p_captain = any(p_starters)) or not (p_vice = any(p_starters)) then
    raise exception 'captain and vice must be starters';
  end if;
  if p_captain = p_vice then
    raise exception 'captain and vice must differ';
  end if;

  if p_chip is not null then
    select count(*) into v_chip_conflict from app.lineups l
    join app.gameweeks g on g.id = l.gameweek_id
    where l.entry_id = v_entry.id and l.chip = p_chip and g.number <=
      (select number from app.gameweeks where id = p_gameweek_id);
    if v_chip_conflict > 0 then
      raise exception 'chip already used this season';
    end if;
  end if;

  insert into app.lineups (entry_id, gameweek_id, captain_player_id, vice_player_id, chip)
  values (v_entry.id, p_gameweek_id, p_captain, p_vice, p_chip)
  on conflict (entry_id, gameweek_id) do update
    set captain_player_id = excluded.captain_player_id,
        vice_player_id = excluded.vice_player_id,
        chip = excluded.chip
  returning * into v_lineup;

  delete from app.lineup_players where lineup_id = v_lineup.id;
  insert into app.lineup_players (lineup_id, player_id, is_starter, slot)
  select v_lineup.id, pl, true, row_number() over () from unnest(p_starters) pl;
  insert into app.lineup_players (lineup_id, player_id, is_starter, slot)
  select v_lineup.id, pl, false, row_number() over () from unnest(p_bench) pl;

  if p_chip is not null then
    select number into v_gw_number from app.gameweeks where id = p_gameweek_id;
    update app.entries set
      chip_wildcard_gw = case when p_chip = 'wildcard' and chip_wildcard_gw is null then v_gw_number else chip_wildcard_gw end,
      chip_bench_boost_gw = case when p_chip = 'bench_boost' and chip_bench_boost_gw is null then v_gw_number else chip_bench_boost_gw end,
      chip_triple_captain_gw = case when p_chip = 'triple_captain' and chip_triple_captain_gw is null then v_gw_number else chip_triple_captain_gw end,
      chip_free_hit_gw = case when p_chip = 'free_hit' and chip_free_hit_gw is null then v_gw_number else chip_free_hit_gw end
    where id = v_entry.id;
  end if;

  return v_lineup;
end;
$$;


--
-- Name: device_tokens; Type: TABLE; Schema: app; Owner: -
--

CREATE TABLE app.device_tokens (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    token text NOT NULL,
    platform text DEFAULT 'android'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: entry_gameweek_results; Type: TABLE; Schema: app; Owner: -
--

CREATE TABLE app.entry_gameweek_results (
    entry_id uuid NOT NULL,
    gameweek_id uuid NOT NULL,
    base_points integer DEFAULT 0 NOT NULL,
    captain_player_id uuid,
    chip_multiplier integer DEFAULT 1 NOT NULL,
    bench_boost_used boolean DEFAULT false NOT NULL,
    transfer_hits integer DEFAULT 0 NOT NULL,
    total_points integer DEFAULT 0 NOT NULL,
    computed_at timestamp with time zone
);


--
-- Name: fixtures; Type: TABLE; Schema: app; Owner: -
--

CREATE TABLE app.fixtures (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    gameweek_id uuid NOT NULL,
    home_team_id uuid NOT NULL,
    away_team_id uuid NOT NULL,
    kickoff_at timestamp with time zone NOT NULL,
    original_kickoff_at timestamp with time zone,
    venue text,
    home_goals integer,
    away_goals integer,
    status app.fixture_status DEFAULT 'scheduled'::app.fixture_status NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: gameweeks; Type: TABLE; Schema: app; Owner: -
--

CREATE TABLE app.gameweeks (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    number integer NOT NULL,
    title text NOT NULL,
    starts_at timestamp with time zone NOT NULL,
    deadline_at timestamp with time zone NOT NULL,
    lock_free_transfers integer DEFAULT 1 NOT NULL,
    is_published boolean DEFAULT false NOT NULL,
    published_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: lineup_players; Type: TABLE; Schema: app; Owner: -
--

CREATE TABLE app.lineup_players (
    lineup_id uuid NOT NULL,
    player_id uuid NOT NULL,
    is_starter boolean DEFAULT true NOT NULL,
    slot integer NOT NULL
);


--
-- Name: player_gameweek_stats; Type: TABLE; Schema: app; Owner: -
--

CREATE TABLE app.player_gameweek_stats (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    fixture_id uuid NOT NULL,
    player_id uuid NOT NULL,
    played boolean DEFAULT false NOT NULL,
    was_starter boolean DEFAULT false NOT NULL,
    goals integer DEFAULT 0 NOT NULL,
    own_goals integer DEFAULT 0 NOT NULL,
    assists integer DEFAULT 0 NOT NULL,
    saves integer DEFAULT 0 NOT NULL,
    conceded integer DEFAULT 0 NOT NULL,
    yellow_cards integer DEFAULT 0 NOT NULL,
    red_cards integer DEFAULT 0 NOT NULL,
    motm boolean DEFAULT false NOT NULL,
    points integer DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT player_gameweek_stats_assists_check CHECK ((assists >= 0)),
    CONSTRAINT player_gameweek_stats_conceded_check CHECK ((conceded >= 0)),
    CONSTRAINT player_gameweek_stats_goals_check CHECK ((goals >= 0)),
    CONSTRAINT player_gameweek_stats_own_goals_check CHECK ((own_goals >= 0)),
    CONSTRAINT player_gameweek_stats_red_cards_check CHECK ((red_cards = ANY (ARRAY[0, 1]))),
    CONSTRAINT player_gameweek_stats_saves_check CHECK ((saves >= 0)),
    CONSTRAINT player_gameweek_stats_yellow_cards_check CHECK ((yellow_cards = ANY (ARRAY[0, 1])))
);


--
-- Name: players; Type: TABLE; Schema: app; Owner: -
--

CREATE TABLE app.players (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    team_id uuid NOT NULL,
    name text NOT NULL,
    name_en text,
    "position" app."position" NOT NULL,
    price numeric(4,1) DEFAULT 4.0 NOT NULL,
    status app.player_status DEFAULT 'available'::app.player_status NOT NULL,
    photo_url text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT players_price_check CHECK (((price >= 2.0) AND (price <= 15.0)))
);


--
-- Name: COLUMN players.photo_url; Type: COMMENT; Schema: app; Owner: -
--

COMMENT ON COLUMN app.players.photo_url IS 'Player headshot URL. Null/empty = the client shows the batch-kit avatar.';


--
-- Name: profiles; Type: TABLE; Schema: app; Owner: -
--

CREATE TABLE app.profiles (
    id uuid NOT NULL,
    username text NOT NULL,
    display_name text NOT NULL,
    batch text NOT NULL,
    role app.user_role DEFAULT 'manager'::app.user_role NOT NULL,
    language text DEFAULT 'ar'::text NOT NULL,
    avatar_url text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: real_teams; Type: TABLE; Schema: app; Owner: -
--

CREATE TABLE app.real_teams (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name text NOT NULL,
    name_en text,
    short_code text,
    logo_url text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: scoring_rules; Type: TABLE; Schema: app; Owner: -
--

CREATE TABLE app.scoring_rules (
    key text NOT NULL,
    label text NOT NULL,
    points integer NOT NULL
);


--
-- Name: settings; Type: TABLE; Schema: app; Owner: -
--

CREATE TABLE app.settings (
    key text NOT NULL,
    value jsonb NOT NULL
);


--
-- Name: transfers; Type: TABLE; Schema: app; Owner: -
--

CREATE TABLE app.transfers (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    entry_id uuid NOT NULL,
    gameweek_id uuid,
    player_in uuid NOT NULL,
    player_out uuid,
    points_hit integer DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    batch_id uuid,
    sell_price numeric(4,1),
    buy_price numeric(4,1),
    hit integer DEFAULT 0 NOT NULL,
    reversed_by uuid,
    seq bigint NOT NULL
);


--
-- Name: transfers_seq_seq; Type: SEQUENCE; Schema: app; Owner: -
--

CREATE SEQUENCE app.transfers_seq_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: transfers_seq_seq; Type: SEQUENCE OWNED BY; Schema: app; Owner: -
--

ALTER SEQUENCE app.transfers_seq_seq OWNED BY app.transfers.seq;


--
-- Name: v_leaderboard; Type: VIEW; Schema: app; Owner: -
--

CREATE VIEW app.v_leaderboard WITH (security_invoker='false') AS
 SELECT e.id AS entry_id,
    e.user_id,
    p.username,
    p.display_name,
    p.batch,
    p.avatar_url,
    e.name AS team_name,
    e.total_points,
    rank() OVER (ORDER BY e.total_points DESC) AS overall_rank
   FROM (app.entries e
     JOIN app.profiles p ON ((p.id = e.user_id)));


--
-- Name: transfers seq; Type: DEFAULT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.transfers ALTER COLUMN seq SET DEFAULT nextval('app.transfers_seq_seq'::regclass);


--
-- Data for Name: device_tokens; Type: TABLE DATA; Schema: app; Owner: -
--

COPY app.device_tokens (id, user_id, token, platform, created_at, updated_at) FROM stdin;
\.


--
-- Data for Name: entries; Type: TABLE DATA; Schema: app; Owner: -
--

COPY app.entries (id, user_id, name, total_points, free_transfers_bank, chip_wildcard_gw, chip_bench_boost_gw, chip_triple_captain_gw, joined_gw, created_at, chip_free_hit_gw) FROM stdin;
209777d6-d243-4b03-afc7-9d7655f888e3	0c96ff1a-6312-47eb-a825-a796a373a93b	فريق تجريبي 1	-4	1	\N	\N	\N	1	2026-11-28 20:10:33.589037+00	\N
3b2e0224-71a8-421a-9888-21651edb52b8	835998fa-d9d2-47ee-8e64-1d90498f325f	فريق تجريبي 2	-4	1	\N	\N	\N	1	2026-11-28 20:10:33.589037+00	\N
12aba60f-cfd0-496e-9899-dce443474ffa	b43ea217-03ec-449b-a21a-ab60b4ccda79	فريق تجريبي 3	-4	1	\N	\N	\N	1	2026-11-28 20:10:33.589037+00	\N
c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	762ef263-6401-433a-9f10-49b71184f107	فريق تجريبي 4	-4	1	\N	\N	\N	1	2026-11-28 20:10:33.589037+00	\N
b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	f14eb7e3-a99b-40d0-b609-ba4411e4c07d	فريق تجريبي 5	-5	1	\N	\N	\N	1	2026-11-28 20:10:33.589037+00	\N
62748826-5b5c-44d6-8918-ce6b10d3fed2	41b41cce-40fc-4c80-8266-8e046c7d5993	فريق تجريبي 6	-4	1	\N	\N	\N	1	2026-11-28 20:10:33.589037+00	\N
\.


--
-- Data for Name: entry_gameweek_results; Type: TABLE DATA; Schema: app; Owner: -
--

COPY app.entry_gameweek_results (entry_id, gameweek_id, base_points, captain_player_id, chip_multiplier, bench_boost_used, transfer_hits, total_points, computed_at) FROM stdin;
209777d6-d243-4b03-afc7-9d7655f888e3	ac77bbbb-611c-45c2-ba4f-20364ab78915	-4	171418f3-5418-418d-b841-1479537b6c5d	2	f	0	-4	2026-11-28 20:10:33.589037+00
3b2e0224-71a8-421a-9888-21651edb52b8	ac77bbbb-611c-45c2-ba4f-20364ab78915	-4	171418f3-5418-418d-b841-1479537b6c5d	2	f	0	-4	2026-11-28 20:10:34.251916+00
12aba60f-cfd0-496e-9899-dce443474ffa	ac77bbbb-611c-45c2-ba4f-20364ab78915	-4	171418f3-5418-418d-b841-1479537b6c5d	2	f	0	-4	2026-11-28 20:10:34.251916+00
c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	ac77bbbb-611c-45c2-ba4f-20364ab78915	-4	171418f3-5418-418d-b841-1479537b6c5d	2	f	0	-4	2026-11-28 20:10:34.251916+00
b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	ac77bbbb-611c-45c2-ba4f-20364ab78915	-5	171418f3-5418-418d-b841-1479537b6c5d	2	f	0	-5	2026-11-28 20:10:34.251916+00
62748826-5b5c-44d6-8918-ce6b10d3fed2	ac77bbbb-611c-45c2-ba4f-20364ab78915	-4	171418f3-5418-418d-b841-1479537b6c5d	2	f	0	-4	2026-11-28 20:10:34.251916+00
\.


--
-- Data for Name: fixtures; Type: TABLE DATA; Schema: app; Owner: -
--

COPY app.fixtures (id, gameweek_id, home_team_id, away_team_id, kickoff_at, original_kickoff_at, venue, home_goals, away_goals, status, created_at) FROM stdin;
d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	ac77bbbb-611c-45c2-ba4f-20364ab78915	4f9c62de-cf36-46e0-a92f-9813f1832a6e	72f9fe7e-282a-441a-80ae-243299a94a75	2026-11-18 22:10:33.589037+00	\N	ملعب جامعة كسلا	3	1	played	2026-11-28 20:10:33.589037+00
09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	ac77bbbb-611c-45c2-ba4f-20364ab78915	0675714b-9d0f-46ca-b84e-b61461ba7981	2e8d628b-1580-4535-a8d5-82a26e1857aa	2026-11-18 23:10:33.589037+00	\N	الصالة المغطاة	2	2	played	2026-11-28 20:10:33.589037+00
ef562222-1580-4320-ab9d-936c5c7225e2	ac77bbbb-611c-45c2-ba4f-20364ab78915	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	2026-11-19 00:10:33.589037+00	\N	ملعب جامعة كسلا	0	2	played	2026-11-28 20:10:33.589037+00
f182c1f6-78c7-4d69-a9a8-3dff2634d098	0ca678f2-2748-473c-8463-6868b2524c9f	4f9c62de-cf36-46e0-a92f-9813f1832a6e	0675714b-9d0f-46ca-b84e-b61461ba7981	2026-12-01 20:10:33.589037+00	\N	ملعب جامعة كسلا	\N	\N	scheduled	2026-11-28 20:10:33.589037+00
c1ee0029-3951-4238-956f-581c6a9aa0cc	0ca678f2-2748-473c-8463-6868b2524c9f	2e8d628b-1580-4535-a8d5-82a26e1857aa	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	2026-12-01 22:10:33.589037+00	\N	الصالة المغطاة	\N	\N	scheduled	2026-11-28 20:10:33.589037+00
4c5678ce-1943-487e-a16e-011f851cea25	0ca678f2-2748-473c-8463-6868b2524c9f	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	72f9fe7e-282a-441a-80ae-243299a94a75	2026-12-01 23:10:33.589037+00	2026-12-01 23:10:33.589037+00	ملعب جامعة كسلا	\N	\N	postponed	2026-11-28 20:10:33.589037+00
\.


--
-- Data for Name: gameweeks; Type: TABLE DATA; Schema: app; Owner: -
--

COPY app.gameweeks (id, number, title, starts_at, deadline_at, lock_free_transfers, is_published, published_at, created_at) FROM stdin;
ac77bbbb-611c-45c2-ba4f-20364ab78915	1	الجولة الأولى — تجريبية	2026-11-18 20:10:33.589037+00	2026-11-17 20:10:33.589037+00	1	t	2026-11-19 20:10:33.589037+00	2026-11-28 20:10:33.589037+00
0ca678f2-2748-473c-8463-6868b2524c9f	2	الجولة الثانية — تجريبية	2026-12-01 20:10:33.589037+00	2026-11-29 22:54:25.711+00	1	f	\N	2026-11-28 20:10:33.589037+00
\.


--
-- Data for Name: lineup_players; Type: TABLE DATA; Schema: app; Owner: -
--

COPY app.lineup_players (lineup_id, player_id, is_starter, slot) FROM stdin;
04f2b0e2-71ca-4241-9a1e-62b86f9a65cd	ea6635ab-ba2d-4790-a141-dbeb7d998da4	t	1
04f2b0e2-71ca-4241-9a1e-62b86f9a65cd	813a99e0-a6b8-41ba-9b4f-599009171fce	t	2
04f2b0e2-71ca-4241-9a1e-62b86f9a65cd	e7ba3aaf-de89-4fc3-9cb7-7af252e3153a	t	3
04f2b0e2-71ca-4241-9a1e-62b86f9a65cd	2918f640-3f5b-48b0-b8ce-14a2377516fc	t	4
04f2b0e2-71ca-4241-9a1e-62b86f9a65cd	2b6d217d-a4e9-40f1-880b-8f5b1731c5dd	t	5
04f2b0e2-71ca-4241-9a1e-62b86f9a65cd	964ff029-3dfd-49b1-9ee5-9d1e1e7e55ad	t	6
04f2b0e2-71ca-4241-9a1e-62b86f9a65cd	aedc7878-f64d-4bac-94ce-1d67d199474b	t	7
04f2b0e2-71ca-4241-9a1e-62b86f9a65cd	e840f564-a629-4eab-870e-c117eb9f54e2	t	8
04f2b0e2-71ca-4241-9a1e-62b86f9a65cd	0b65b4a6-3a25-4e37-be8e-d851d95dfc55	t	9
04f2b0e2-71ca-4241-9a1e-62b86f9a65cd	171418f3-5418-418d-b841-1479537b6c5d	t	10
04f2b0e2-71ca-4241-9a1e-62b86f9a65cd	8b98124d-6063-4eac-ba8f-d73010c0d85e	t	11
04f2b0e2-71ca-4241-9a1e-62b86f9a65cd	e0e55403-b6e3-40c1-812f-4a718a1fb1e5	f	1
04f2b0e2-71ca-4241-9a1e-62b86f9a65cd	cb488de1-8149-46ab-9a2f-98ca275d48de	f	2
04f2b0e2-71ca-4241-9a1e-62b86f9a65cd	42a93698-62b9-4318-b4bd-9a13c25ad937	f	3
04f2b0e2-71ca-4241-9a1e-62b86f9a65cd	e58d0bcf-8c01-409c-9782-0f3284bc83f3	f	4
04333f25-bb3c-45eb-9ad9-dc4ef0b8e08f	ea6635ab-ba2d-4790-a141-dbeb7d998da4	t	1
04333f25-bb3c-45eb-9ad9-dc4ef0b8e08f	813a99e0-a6b8-41ba-9b4f-599009171fce	t	2
04333f25-bb3c-45eb-9ad9-dc4ef0b8e08f	e7ba3aaf-de89-4fc3-9cb7-7af252e3153a	t	3
04333f25-bb3c-45eb-9ad9-dc4ef0b8e08f	2918f640-3f5b-48b0-b8ce-14a2377516fc	t	4
04333f25-bb3c-45eb-9ad9-dc4ef0b8e08f	2b6d217d-a4e9-40f1-880b-8f5b1731c5dd	t	5
04333f25-bb3c-45eb-9ad9-dc4ef0b8e08f	964ff029-3dfd-49b1-9ee5-9d1e1e7e55ad	t	6
04333f25-bb3c-45eb-9ad9-dc4ef0b8e08f	aedc7878-f64d-4bac-94ce-1d67d199474b	t	7
04333f25-bb3c-45eb-9ad9-dc4ef0b8e08f	e840f564-a629-4eab-870e-c117eb9f54e2	t	8
04333f25-bb3c-45eb-9ad9-dc4ef0b8e08f	0b65b4a6-3a25-4e37-be8e-d851d95dfc55	t	9
04333f25-bb3c-45eb-9ad9-dc4ef0b8e08f	171418f3-5418-418d-b841-1479537b6c5d	t	10
04333f25-bb3c-45eb-9ad9-dc4ef0b8e08f	8b98124d-6063-4eac-ba8f-d73010c0d85e	t	11
04333f25-bb3c-45eb-9ad9-dc4ef0b8e08f	e0e55403-b6e3-40c1-812f-4a718a1fb1e5	f	1
04333f25-bb3c-45eb-9ad9-dc4ef0b8e08f	cb488de1-8149-46ab-9a2f-98ca275d48de	f	2
04333f25-bb3c-45eb-9ad9-dc4ef0b8e08f	42a93698-62b9-4318-b4bd-9a13c25ad937	f	3
04333f25-bb3c-45eb-9ad9-dc4ef0b8e08f	e58d0bcf-8c01-409c-9782-0f3284bc83f3	f	4
4d6b1f8b-7c0f-44c5-8302-9eeb91a55cf4	ea6635ab-ba2d-4790-a141-dbeb7d998da4	t	1
4d6b1f8b-7c0f-44c5-8302-9eeb91a55cf4	813a99e0-a6b8-41ba-9b4f-599009171fce	t	2
4d6b1f8b-7c0f-44c5-8302-9eeb91a55cf4	e7ba3aaf-de89-4fc3-9cb7-7af252e3153a	t	3
4d6b1f8b-7c0f-44c5-8302-9eeb91a55cf4	2918f640-3f5b-48b0-b8ce-14a2377516fc	t	4
4d6b1f8b-7c0f-44c5-8302-9eeb91a55cf4	2b6d217d-a4e9-40f1-880b-8f5b1731c5dd	t	5
4d6b1f8b-7c0f-44c5-8302-9eeb91a55cf4	964ff029-3dfd-49b1-9ee5-9d1e1e7e55ad	t	6
4d6b1f8b-7c0f-44c5-8302-9eeb91a55cf4	aedc7878-f64d-4bac-94ce-1d67d199474b	t	7
4d6b1f8b-7c0f-44c5-8302-9eeb91a55cf4	0b65b4a6-3a25-4e37-be8e-d851d95dfc55	t	8
4d6b1f8b-7c0f-44c5-8302-9eeb91a55cf4	171418f3-5418-418d-b841-1479537b6c5d	t	9
4d6b1f8b-7c0f-44c5-8302-9eeb91a55cf4	8b98124d-6063-4eac-ba8f-d73010c0d85e	t	10
4d6b1f8b-7c0f-44c5-8302-9eeb91a55cf4	e58d0bcf-8c01-409c-9782-0f3284bc83f3	t	11
4d6b1f8b-7c0f-44c5-8302-9eeb91a55cf4	e0e55403-b6e3-40c1-812f-4a718a1fb1e5	f	1
4d6b1f8b-7c0f-44c5-8302-9eeb91a55cf4	cb488de1-8149-46ab-9a2f-98ca275d48de	f	2
4d6b1f8b-7c0f-44c5-8302-9eeb91a55cf4	e840f564-a629-4eab-870e-c117eb9f54e2	f	3
4d6b1f8b-7c0f-44c5-8302-9eeb91a55cf4	42a93698-62b9-4318-b4bd-9a13c25ad937	f	4
083eaaa9-b260-4035-af89-b3486c483c06	ea6635ab-ba2d-4790-a141-dbeb7d998da4	t	1
083eaaa9-b260-4035-af89-b3486c483c06	813a99e0-a6b8-41ba-9b4f-599009171fce	t	2
083eaaa9-b260-4035-af89-b3486c483c06	e7ba3aaf-de89-4fc3-9cb7-7af252e3153a	t	3
083eaaa9-b260-4035-af89-b3486c483c06	2918f640-3f5b-48b0-b8ce-14a2377516fc	t	4
083eaaa9-b260-4035-af89-b3486c483c06	964ff029-3dfd-49b1-9ee5-9d1e1e7e55ad	t	5
083eaaa9-b260-4035-af89-b3486c483c06	aedc7878-f64d-4bac-94ce-1d67d199474b	t	6
083eaaa9-b260-4035-af89-b3486c483c06	0b65b4a6-3a25-4e37-be8e-d851d95dfc55	t	7
083eaaa9-b260-4035-af89-b3486c483c06	e840f564-a629-4eab-870e-c117eb9f54e2	t	8
083eaaa9-b260-4035-af89-b3486c483c06	42a93698-62b9-4318-b4bd-9a13c25ad937	t	9
083eaaa9-b260-4035-af89-b3486c483c06	171418f3-5418-418d-b841-1479537b6c5d	t	10
083eaaa9-b260-4035-af89-b3486c483c06	8b98124d-6063-4eac-ba8f-d73010c0d85e	t	11
083eaaa9-b260-4035-af89-b3486c483c06	e0e55403-b6e3-40c1-812f-4a718a1fb1e5	f	1
083eaaa9-b260-4035-af89-b3486c483c06	2b6d217d-a4e9-40f1-880b-8f5b1731c5dd	f	2
083eaaa9-b260-4035-af89-b3486c483c06	cb488de1-8149-46ab-9a2f-98ca275d48de	f	3
083eaaa9-b260-4035-af89-b3486c483c06	e58d0bcf-8c01-409c-9782-0f3284bc83f3	f	4
f2914fee-3c48-4208-993f-18461c3cee6d	ea6635ab-ba2d-4790-a141-dbeb7d998da4	t	1
f2914fee-3c48-4208-993f-18461c3cee6d	813a99e0-a6b8-41ba-9b4f-599009171fce	t	2
f2914fee-3c48-4208-993f-18461c3cee6d	e7ba3aaf-de89-4fc3-9cb7-7af252e3153a	t	3
f2914fee-3c48-4208-993f-18461c3cee6d	2918f640-3f5b-48b0-b8ce-14a2377516fc	t	4
f2914fee-3c48-4208-993f-18461c3cee6d	cb488de1-8149-46ab-9a2f-98ca275d48de	t	5
f2914fee-3c48-4208-993f-18461c3cee6d	2b6d217d-a4e9-40f1-880b-8f5b1731c5dd	t	6
f2914fee-3c48-4208-993f-18461c3cee6d	964ff029-3dfd-49b1-9ee5-9d1e1e7e55ad	t	7
f2914fee-3c48-4208-993f-18461c3cee6d	aedc7878-f64d-4bac-94ce-1d67d199474b	t	8
f2914fee-3c48-4208-993f-18461c3cee6d	0b65b4a6-3a25-4e37-be8e-d851d95dfc55	t	9
f2914fee-3c48-4208-993f-18461c3cee6d	171418f3-5418-418d-b841-1479537b6c5d	t	10
f2914fee-3c48-4208-993f-18461c3cee6d	8b98124d-6063-4eac-ba8f-d73010c0d85e	t	11
f2914fee-3c48-4208-993f-18461c3cee6d	e0e55403-b6e3-40c1-812f-4a718a1fb1e5	f	1
f2914fee-3c48-4208-993f-18461c3cee6d	e840f564-a629-4eab-870e-c117eb9f54e2	f	2
f2914fee-3c48-4208-993f-18461c3cee6d	42a93698-62b9-4318-b4bd-9a13c25ad937	f	3
f2914fee-3c48-4208-993f-18461c3cee6d	e58d0bcf-8c01-409c-9782-0f3284bc83f3	f	4
592626a2-8db4-411d-8af9-73e8fafc5465	ea6635ab-ba2d-4790-a141-dbeb7d998da4	t	1
592626a2-8db4-411d-8af9-73e8fafc5465	813a99e0-a6b8-41ba-9b4f-599009171fce	t	2
592626a2-8db4-411d-8af9-73e8fafc5465	e7ba3aaf-de89-4fc3-9cb7-7af252e3153a	t	3
592626a2-8db4-411d-8af9-73e8fafc5465	2918f640-3f5b-48b0-b8ce-14a2377516fc	t	4
592626a2-8db4-411d-8af9-73e8fafc5465	2b6d217d-a4e9-40f1-880b-8f5b1731c5dd	t	5
592626a2-8db4-411d-8af9-73e8fafc5465	964ff029-3dfd-49b1-9ee5-9d1e1e7e55ad	t	6
592626a2-8db4-411d-8af9-73e8fafc5465	aedc7878-f64d-4bac-94ce-1d67d199474b	t	7
592626a2-8db4-411d-8af9-73e8fafc5465	0b65b4a6-3a25-4e37-be8e-d851d95dfc55	t	8
592626a2-8db4-411d-8af9-73e8fafc5465	e840f564-a629-4eab-870e-c117eb9f54e2	t	9
592626a2-8db4-411d-8af9-73e8fafc5465	42a93698-62b9-4318-b4bd-9a13c25ad937	t	10
592626a2-8db4-411d-8af9-73e8fafc5465	171418f3-5418-418d-b841-1479537b6c5d	t	11
592626a2-8db4-411d-8af9-73e8fafc5465	e0e55403-b6e3-40c1-812f-4a718a1fb1e5	f	1
592626a2-8db4-411d-8af9-73e8fafc5465	cb488de1-8149-46ab-9a2f-98ca275d48de	f	2
592626a2-8db4-411d-8af9-73e8fafc5465	8b98124d-6063-4eac-ba8f-d73010c0d85e	f	3
592626a2-8db4-411d-8af9-73e8fafc5465	e58d0bcf-8c01-409c-9782-0f3284bc83f3	f	4
d973f822-e571-4a68-ba71-5a522f2fe74a	813a99e0-a6b8-41ba-9b4f-599009171fce	t	2
d973f822-e571-4a68-ba71-5a522f2fe74a	e7ba3aaf-de89-4fc3-9cb7-7af252e3153a	t	3
d973f822-e571-4a68-ba71-5a522f2fe74a	2918f640-3f5b-48b0-b8ce-14a2377516fc	t	4
d973f822-e571-4a68-ba71-5a522f2fe74a	2b6d217d-a4e9-40f1-880b-8f5b1731c5dd	t	5
d973f822-e571-4a68-ba71-5a522f2fe74a	aedc7878-f64d-4bac-94ce-1d67d199474b	t	7
d973f822-e571-4a68-ba71-5a522f2fe74a	0b65b4a6-3a25-4e37-be8e-d851d95dfc55	t	8
d973f822-e571-4a68-ba71-5a522f2fe74a	e840f564-a629-4eab-870e-c117eb9f54e2	t	9
d973f822-e571-4a68-ba71-5a522f2fe74a	171418f3-5418-418d-b841-1479537b6c5d	t	10
d973f822-e571-4a68-ba71-5a522f2fe74a	8b98124d-6063-4eac-ba8f-d73010c0d85e	t	11
d973f822-e571-4a68-ba71-5a522f2fe74a	e0e55403-b6e3-40c1-812f-4a718a1fb1e5	f	1
d973f822-e571-4a68-ba71-5a522f2fe74a	cb488de1-8149-46ab-9a2f-98ca275d48de	f	2
d973f822-e571-4a68-ba71-5a522f2fe74a	42a93698-62b9-4318-b4bd-9a13c25ad937	f	3
d973f822-e571-4a68-ba71-5a522f2fe74a	e58d0bcf-8c01-409c-9782-0f3284bc83f3	f	4
d973f822-e571-4a68-ba71-5a522f2fe74a	31f2dbda-6446-476a-8b87-f04653ffcaeb	t	1
d973f822-e571-4a68-ba71-5a522f2fe74a	24367909-27b4-4bf6-be99-8ba3c8e648e7	t	6
\.


--
-- Data for Name: lineups; Type: TABLE DATA; Schema: app; Owner: -
--

COPY app.lineups (id, entry_id, gameweek_id, captain_player_id, vice_player_id, chip, on_time, computed_points, points_applied, created_at) FROM stdin;
04f2b0e2-71ca-4241-9a1e-62b86f9a65cd	209777d6-d243-4b03-afc7-9d7655f888e3	ac77bbbb-611c-45c2-ba4f-20364ab78915	171418f3-5418-418d-b841-1479537b6c5d	8b98124d-6063-4eac-ba8f-d73010c0d85e	\N	t	-4	t	2026-11-28 20:10:33.589037+00
04333f25-bb3c-45eb-9ad9-dc4ef0b8e08f	3b2e0224-71a8-421a-9888-21651edb52b8	ac77bbbb-611c-45c2-ba4f-20364ab78915	171418f3-5418-418d-b841-1479537b6c5d	8b98124d-6063-4eac-ba8f-d73010c0d85e	\N	t	-4	t	2026-11-28 20:10:34.251916+00
4d6b1f8b-7c0f-44c5-8302-9eeb91a55cf4	12aba60f-cfd0-496e-9899-dce443474ffa	ac77bbbb-611c-45c2-ba4f-20364ab78915	171418f3-5418-418d-b841-1479537b6c5d	8b98124d-6063-4eac-ba8f-d73010c0d85e	\N	t	-4	t	2026-11-28 20:10:34.251916+00
083eaaa9-b260-4035-af89-b3486c483c06	c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	ac77bbbb-611c-45c2-ba4f-20364ab78915	171418f3-5418-418d-b841-1479537b6c5d	8b98124d-6063-4eac-ba8f-d73010c0d85e	\N	t	-4	t	2026-11-28 20:10:34.251916+00
f2914fee-3c48-4208-993f-18461c3cee6d	b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	ac77bbbb-611c-45c2-ba4f-20364ab78915	171418f3-5418-418d-b841-1479537b6c5d	8b98124d-6063-4eac-ba8f-d73010c0d85e	\N	t	-5	t	2026-11-28 20:10:34.251916+00
592626a2-8db4-411d-8af9-73e8fafc5465	62748826-5b5c-44d6-8918-ce6b10d3fed2	ac77bbbb-611c-45c2-ba4f-20364ab78915	171418f3-5418-418d-b841-1479537b6c5d	964ff029-3dfd-49b1-9ee5-9d1e1e7e55ad	\N	t	-4	t	2026-11-28 20:10:34.251916+00
d973f822-e571-4a68-ba71-5a522f2fe74a	62748826-5b5c-44d6-8918-ce6b10d3fed2	0ca678f2-2748-473c-8463-6868b2524c9f	24367909-27b4-4bf6-be99-8ba3c8e648e7	171418f3-5418-418d-b841-1479537b6c5d	\N	t	\N	f	2026-11-29 21:39:32.070072+00
\.


--
-- Data for Name: player_gameweek_stats; Type: TABLE DATA; Schema: app; Owner: -
--

COPY app.player_gameweek_stats (id, fixture_id, player_id, played, was_starter, goals, own_goals, assists, saves, conceded, yellow_cards, red_cards, motm, points, created_at) FROM stdin;
ce0ce52d-3bc4-41e7-bc70-235cfbe3aee3	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	24367909-27b4-4bf6-be99-8ba3c8e648e7	t	t	2	0	0	0	2	0	0	t	14	2026-11-28 20:10:33.589037+00
09704a50-c0f9-471b-84d1-5dfe909c7599	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	f6b5dbf6-406e-49d2-935f-adca36c7d0c0	t	t	1	0	0	0	2	0	0	f	6	2026-11-28 20:10:33.589037+00
536e61c5-59ca-467f-b1e9-b700f378ee2c	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	224e42f6-20fe-4f44-85ee-9c044603d5b2	t	t	0	0	0	0	2	0	0	f	1	2026-11-28 20:10:33.589037+00
af10a965-e7a2-47c4-be01-f4046f719297	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	3340b1bf-5220-44c2-99d4-da383689bebb	t	t	0	0	0	0	2	0	0	f	1	2026-11-28 20:10:33.589037+00
a16ed9d4-aff0-4dda-bbb1-74e8be3f5834	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	d556c548-e1b5-41bb-86c7-7bb6aae4dd2c	t	t	0	0	1	0	2	0	0	f	4	2026-11-28 20:10:33.589037+00
b1a8c214-e6b0-41ea-9974-4a3c008f9d5b	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	50cb1266-dd4e-4fd3-a3cc-b32bf94672db	t	t	0	0	0	0	2	0	0	f	0	2026-11-28 20:10:33.589037+00
d49be383-10e5-49e1-89cc-6847659fe042	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	49678b9e-3be6-4158-bdbc-7a45a2f73460	f	f	0	0	0	0	2	1	0	f	-3	2026-11-28 20:10:33.589037+00
b3ecf029-148e-45de-b9f2-bb91e36215b0	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	862328b1-32dd-479c-94eb-e4dfa196094b	f	f	0	0	0	0	2	0	0	f	0	2026-11-28 20:10:33.589037+00
77e62b01-7837-405c-8758-53885e8c56ac	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	a78eff27-e00c-47bf-b2eb-67a743c98db4	f	f	0	0	0	0	2	0	0	f	0	2026-11-28 20:10:33.589037+00
6e6b2980-df7e-4a39-a027-51d77e8fb6b3	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	36607dc6-0ab8-46e9-9b90-be5d65b9312e	f	f	0	0	0	0	2	0	0	f	-1	2026-11-28 20:10:33.589037+00
53d2a0a1-5c92-4ede-a595-7adb29bc869a	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	612479c2-ca4b-4e03-a5fc-6f08b2e6f835	f	f	0	0	0	0	2	0	0	f	-1	2026-11-28 20:10:33.589037+00
165a32d0-8edc-44e9-8c2c-c1ecfed5e577	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	aedc7878-f64d-4bac-94ce-1d67d199474b	f	f	0	0	0	0	2	0	0	f	0	2026-11-28 20:10:33.589037+00
de9502f3-0e61-4c6c-9d83-bbcfc51cd64c	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	03b73292-795a-49dc-b462-fa26e5e2741a	f	f	0	0	0	0	2	0	0	f	-1	2026-11-28 20:10:33.589037+00
bb04d4f8-a790-431c-847f-d038b19cf191	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	731ea81c-e6c0-48e5-b80d-dbcb1590c048	f	f	0	0	0	0	2	0	0	f	-1	2026-11-28 20:10:33.589037+00
af36fe83-acba-4514-91ac-834cde79695e	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	cb488de1-8149-46ab-9a2f-98ca275d48de	f	f	0	0	0	0	2	0	0	f	-1	2026-11-28 20:10:33.589037+00
8354af2f-871d-449c-b49c-39a245cfb789	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	cacea7de-7c04-48c2-86ec-a51c2a050334	t	t	2	0	0	0	2	0	0	t	12	2026-11-28 20:10:33.589037+00
2273cf33-f208-460a-9f30-f9b58c4b525e	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	edbcc6b1-0aaa-4110-9af8-ae153c10e6b1	t	t	1	0	0	0	2	0	0	f	5	2026-11-28 20:10:33.589037+00
77b133be-08b7-4af6-a012-9ed542ed08a5	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	935682fa-1cd0-4550-9342-b8ba4f03aeea	t	t	0	0	1	0	2	0	0	f	4	2026-11-28 20:10:33.589037+00
94c02299-ecda-4bab-94e9-a34b200a959a	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	9ffe1e68-f172-42f5-a15a-51909e7ed5ee	t	t	0	0	0	0	2	0	0	f	1	2026-11-28 20:10:33.589037+00
ecd27201-9f0a-4eb9-9c7e-2700b782e087	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	d6e8ba51-1717-415c-b790-0220a0ec7d77	t	t	0	0	1	0	2	0	0	f	3	2026-11-28 20:10:33.589037+00
1ca453ca-bf42-4b2c-a0d1-fe24741e05af	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	1681ed04-d657-4e77-92ff-e09a5df168af	t	t	0	0	0	0	2	0	0	f	0	2026-11-28 20:10:33.589037+00
3068d3bf-ed92-4805-bb48-3d69579a7800	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	8506c220-afca-4b69-b5e0-c908f0393a93	f	f	0	0	0	0	2	1	0	f	-2	2026-11-28 20:10:33.589037+00
72d518e9-fb39-4d9f-97c8-1fd13a7ae13b	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	9ffec31e-d627-423f-ba77-d6c3b3e412ec	f	f	0	0	0	0	2	0	0	f	-1	2026-11-28 20:10:33.589037+00
b4421aed-d089-4f44-bb90-5defffc97aea	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	b8642f17-31e4-440c-9378-b256cf1812b1	f	f	0	0	0	0	2	0	0	f	-1	2026-11-28 20:10:33.589037+00
2ee922f1-a22a-4f40-bc25-a6ce8d02e8f8	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	4fe7c5ac-cab4-43ed-8a6c-d0358fc69770	f	f	0	0	0	0	2	0	0	f	0	2026-11-28 20:10:33.589037+00
6a949162-c809-40e7-80da-c61b3b3c35ff	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	8b98124d-6063-4eac-ba8f-d73010c0d85e	f	f	0	0	0	0	2	0	0	f	0	2026-11-28 20:10:33.589037+00
855bf8cd-a1fc-4c5f-8d28-ea98295b47ae	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	278f178b-7c50-46ff-9262-0abb0525b04a	f	f	0	0	0	0	2	0	0	f	-1	2026-11-28 20:10:33.589037+00
beb7effc-8ded-4e55-b6fe-414b50ed4fb5	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	964ff029-3dfd-49b1-9ee5-9d1e1e7e55ad	f	f	0	0	0	0	2	0	0	f	0	2026-11-28 20:10:33.589037+00
11da4d67-f1cf-41cb-ae7b-392e4894d9c0	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	d2e77ef3-802b-4c42-aa17-1e7814c59aae	f	f	0	0	0	0	2	0	0	f	-1	2026-11-28 20:10:33.589037+00
d0a0bc3e-5879-4f23-8dad-33ac00900811	09af7d4f-b62c-4ce2-81a5-f8dfc6896c94	e7ba3aaf-de89-4fc3-9cb7-7af252e3153a	f	f	0	0	0	0	2	0	0	f	-1	2026-11-28 20:10:33.589037+00
996b99db-eab0-4ddb-abd2-b5a9ee9c7fbf	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	d95190ef-daf0-458c-8f78-c7a19a939974	t	t	2	0	0	0	1	0	0	t	12	2026-11-28 20:10:33.589037+00
1f3728a3-d64b-4963-9528-d97a549b8826	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	d61993a4-d986-4aad-84b7-ad208f75eb67	t	t	1	0	0	0	1	0	0	f	6	2026-11-28 20:10:33.589037+00
f86a236a-d752-42e9-8e37-1ddde9d7c6ce	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	c047274f-d9c3-48c9-ad48-a3b857c8bc11	t	t	0	0	1	0	1	0	0	f	4	2026-11-28 20:10:33.589037+00
0bfc1db2-4aec-42c1-8a58-0ea0798984d7	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	8537c846-3ee7-43d0-a54e-dc079900f765	t	t	0	0	0	0	1	0	0	f	1	2026-11-28 20:10:33.589037+00
73de0f74-6d29-4026-8590-9f3ee11050bb	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	09deaf43-1b70-44af-878a-1f47bde22ff0	t	t	0	0	1	0	1	0	0	f	4	2026-11-28 20:10:33.589037+00
bc6854c9-4966-44ff-9b3f-97c4224c77f5	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	9a2ddf96-586f-4c58-bd7d-078961c78791	t	t	0	0	0	0	1	0	0	f	1	2026-11-28 20:10:33.589037+00
39de9394-cb86-4ab8-be57-f30b684afa1f	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	8072d085-175f-4491-b5cc-b6726c254024	f	f	0	0	0	0	1	1	0	f	-2	2026-11-28 20:10:33.589037+00
b096f84a-b046-490b-b117-ebf6109513b4	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	9f447a3f-6828-487e-bd76-056e8ccd90f1	f	f	0	0	0	0	1	0	0	f	0	2026-11-28 20:10:33.589037+00
77cdaeda-3d52-4192-bc04-9880c9672a25	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	98add4e9-3998-44e1-b099-b773f1a7e0ae	f	f	0	0	0	0	1	0	0	f	0	2026-11-28 20:10:33.589037+00
d7f76c88-d9ec-487f-9392-9f1c5473b8fe	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	1a8603d0-855e-44cc-bf7f-be87e5c8cc58	f	f	0	0	0	0	1	0	0	f	0	2026-11-28 20:10:33.589037+00
250f6772-57fe-40b9-9b15-56fa5b480ae1	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	556dab78-6a93-4196-a850-3d8ccd19da1b	f	f	0	0	0	0	1	0	0	f	0	2026-11-28 20:10:33.589037+00
0841184f-056d-4ca5-84c8-abd8e8a972ed	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	99b96e6c-b332-46e6-ae04-1b2270a64dd6	f	f	0	0	0	0	1	0	0	f	0	2026-11-28 20:10:33.589037+00
a4757549-937e-4091-acd3-032ad599cee3	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	380e0a50-d1bf-40e7-8d67-858c7b9beff6	f	f	0	0	0	0	1	0	0	f	0	2026-11-28 20:10:33.589037+00
45844ab6-60a4-4350-abe4-3a5a9f8cf0dd	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	3270e52d-e683-434e-992f-b09d846fc8d4	f	f	0	0	0	0	1	0	0	f	0	2026-11-28 20:10:33.589037+00
88212364-2f0e-4556-86e1-0cacc610a488	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	2b6d217d-a4e9-40f1-880b-8f5b1731c5dd	f	f	0	0	0	0	1	0	0	f	0	2026-11-28 20:10:33.589037+00
e020c520-13a6-452b-997e-7a52e3da55eb	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	3e53697c-3868-483e-b3f9-72929c0db758	t	t	2	0	0	0	3	0	0	t	12	2026-11-28 20:10:33.589037+00
87811cb2-c8b8-4715-ad3e-dc3181fae545	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	4234498a-44dc-4543-9a2a-4107e9d27234	t	t	1	0	0	0	3	0	0	f	5	2026-11-28 20:10:33.589037+00
9df2bd85-9445-4cdd-82f8-30b6cbd21151	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	3619772e-480f-4c81-94fb-6488546c21f4	t	t	0	0	1	0	3	0	0	f	4	2026-11-28 20:10:33.589037+00
42b10065-becb-47ea-850b-eea948d87a00	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	86eca233-c321-4353-98b3-a57d4ed51653	t	t	0	0	0	0	3	0	0	f	0	2026-11-28 20:10:33.589037+00
4e273eff-4066-4f7b-929a-075627d2f524	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	46870b84-1be4-46b0-956a-b530e13ef4a2	t	t	0	0	1	0	3	0	0	f	3	2026-11-28 20:10:33.589037+00
3da40be0-697d-4bc4-974f-83735c2c7313	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	aa9f3541-0387-438a-beea-f4202b31cb35	t	t	0	0	0	0	3	0	0	f	1	2026-11-28 20:10:33.589037+00
f7ea7d06-e1c9-478d-84d9-02a471c517c1	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	649f45ed-3c74-4bc4-8e18-d8bd65903404	f	f	0	0	0	0	3	1	0	f	-2	2026-11-28 20:10:33.589037+00
13b72d43-2608-4efd-8a83-99ed888b66d5	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	2dfb9c29-309b-44ed-b210-f02a52e736d8	f	f	0	0	0	0	3	0	0	f	-1	2026-11-28 20:10:33.589037+00
d68200ef-c90b-48af-b39a-dd70bc9b5f54	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	be63b9a2-6161-4457-b2b5-477ebeb50cf5	f	f	0	0	0	0	3	0	0	f	0	2026-11-28 20:10:33.589037+00
61e88d05-8bb6-4793-8f2e-3ed297b48779	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	876e6797-62ab-43f7-8087-4b5a60695cf2	f	f	0	0	0	0	3	0	0	f	0	2026-11-28 20:10:33.589037+00
bce1aff5-2172-4885-b8b3-db8605801cd5	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	630c3890-c124-4438-842a-d79a5b50b984	f	f	0	0	0	0	3	0	0	f	-1	2026-11-28 20:10:33.589037+00
62d41b82-1304-4ec1-b56d-be0aabb8d300	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	e840f564-a629-4eab-870e-c117eb9f54e2	f	f	0	0	0	0	3	0	0	f	0	2026-11-28 20:10:33.589037+00
ff4f9529-c3c7-4de3-9a7d-bff6b41577f1	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	813a99e0-a6b8-41ba-9b4f-599009171fce	f	f	0	0	0	0	3	0	0	f	-1	2026-11-28 20:10:33.589037+00
ac4d2971-f1c1-4943-88c5-cc9fa9f7d4e8	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	e32e5b5f-56e5-4f4a-bfcf-5758690f3ed7	f	f	0	0	0	0	3	0	0	f	-1	2026-11-28 20:10:33.589037+00
7583fe79-3ed4-4d25-a35c-2033222f8df2	d6cbc96a-20a7-4e56-8a8c-2b846bafb63a	31f2dbda-6446-476a-8b87-f04653ffcaeb	f	f	0	0	0	0	3	0	0	f	-1	2026-11-28 20:10:33.589037+00
5bbdbfe3-74ca-4733-875d-f97a1669ef15	ef562222-1580-4320-ab9d-936c5c7225e2	ee72635f-89e0-4b29-a041-e5add7d048cb	t	t	2	0	0	0	0	0	0	t	12	2026-11-28 20:10:33.589037+00
609e8e55-2ed1-4da9-bc20-59f98cce3394	ef562222-1580-4320-ab9d-936c5c7225e2	ae86cc35-36cb-4182-9a66-c3f31f661316	t	t	1	0	0	0	0	0	0	f	5	2026-11-28 20:10:33.589037+00
296ea0d4-1e5c-4108-bdc5-5179f59bebfa	ef562222-1580-4320-ab9d-936c5c7225e2	5f161480-bc78-499b-b623-08250809d681	t	t	0	0	1	0	0	0	0	f	8	2026-11-28 20:10:33.589037+00
b6f84d3d-1a7e-484b-9e26-32f2d62f93ae	ef562222-1580-4320-ab9d-936c5c7225e2	e05c8416-6226-4a95-bddc-d02a308fff09	t	t	0	0	0	0	0	0	0	f	2	2026-11-28 20:10:33.589037+00
04aab462-b9a8-4ffa-b111-56b86032b9c5	ef562222-1580-4320-ab9d-936c5c7225e2	822aac1b-11e5-43b0-9e77-b7dce2c6827e	t	t	0	0	1	0	0	0	0	f	8	2026-11-28 20:10:33.589037+00
2e5a009f-a403-4305-803d-c88045021508	ef562222-1580-4320-ab9d-936c5c7225e2	78242cb1-22db-4700-abd2-a6207a734769	t	t	0	0	0	0	0	0	0	f	2	2026-11-28 20:10:33.589037+00
a79da7aa-bf34-4070-8358-95f8d6817f05	ef562222-1580-4320-ab9d-936c5c7225e2	d8eef784-045b-4641-a777-29c14e61ad50	f	f	0	0	0	0	0	1	0	f	-2	2026-11-28 20:10:33.589037+00
754661ff-19b8-43b4-ac4b-2e20c63e3f41	ef562222-1580-4320-ab9d-936c5c7225e2	99842b93-298d-480d-bb1b-b04499608364	f	f	0	0	0	0	0	0	0	f	0	2026-11-28 20:10:33.589037+00
3bab68bf-0878-4820-8697-2514cdeed839	ef562222-1580-4320-ab9d-936c5c7225e2	7f6101c4-b011-4937-a757-80421ebd4a41	f	f	0	0	0	0	0	0	0	f	0	2026-11-28 20:10:33.589037+00
e8f2fc45-8994-4c15-a270-df93b125376f	ef562222-1580-4320-ab9d-936c5c7225e2	e58d0bcf-8c01-409c-9782-0f3284bc83f3	f	f	0	0	0	0	0	0	0	f	0	2026-11-28 20:10:33.589037+00
b455618f-7463-468d-b397-fcbddedb454d	ef562222-1580-4320-ab9d-936c5c7225e2	e6efb8e5-af46-4930-9c25-0c41986a5dab	f	f	0	0	0	0	0	0	0	f	0	2026-11-28 20:10:33.589037+00
ea262d02-3a28-4df5-a1ba-2901c76c9c7a	ef562222-1580-4320-ab9d-936c5c7225e2	67b8f596-8dda-48dc-923e-fa950f852ded	f	f	0	0	0	0	0	0	0	f	0	2026-11-28 20:10:33.589037+00
c14089f8-db60-44d5-8870-558a3d9687f1	ef562222-1580-4320-ab9d-936c5c7225e2	0b65b4a6-3a25-4e37-be8e-d851d95dfc55	f	f	0	0	0	0	0	0	0	f	0	2026-11-28 20:10:33.589037+00
4fbae322-58ef-4e13-a71c-6a8cfafbc407	ef562222-1580-4320-ab9d-936c5c7225e2	d5f2a1db-250c-4981-8442-bf332098695b	f	f	0	0	0	0	0	0	0	f	0	2026-11-28 20:10:33.589037+00
0e771eeb-5967-4eea-a1e1-07c8f1611ed8	ef562222-1580-4320-ab9d-936c5c7225e2	e0e55403-b6e3-40c1-812f-4a718a1fb1e5	f	f	0	0	0	0	0	0	0	f	0	2026-11-28 20:10:33.589037+00
48e4d356-7605-4077-8c6b-24b251fba3e1	ef562222-1580-4320-ab9d-936c5c7225e2	a9b54261-572d-4683-912b-263c37c07278	t	t	2	0	0	0	2	0	0	t	12	2026-11-28 20:10:33.589037+00
630b2f41-8a6b-46a5-8ab0-a0b56def6bcc	ef562222-1580-4320-ab9d-936c5c7225e2	ce3fc2f9-c484-4a85-86f7-9067b80efa78	t	t	1	0	0	0	2	0	0	f	6	2026-11-28 20:10:33.589037+00
64c1b907-0989-4aa9-824f-74acd4bfea85	ef562222-1580-4320-ab9d-936c5c7225e2	e22b3394-5db8-4ac1-b498-f2b8848bec64	t	t	0	0	0	0	2	0	0	f	1	2026-11-28 20:10:33.589037+00
62d88ae8-efb0-4f45-9cac-0468090bc0e3	ef562222-1580-4320-ab9d-936c5c7225e2	006608d0-14b9-42e7-af20-e796dcfe12e3	t	t	0	0	0	0	2	0	0	f	1	2026-11-28 20:10:33.589037+00
3ccf1a81-4bd2-421f-b345-08ac1727e8fe	ef562222-1580-4320-ab9d-936c5c7225e2	3208c8b4-1e78-4c37-a903-4a4371a6ed35	t	t	0	0	1	0	2	0	0	f	3	2026-11-28 20:10:33.589037+00
6cf038fe-b80c-48fa-b9cb-c5e09e2163de	ef562222-1580-4320-ab9d-936c5c7225e2	c24fb918-45cd-4a73-b888-a8345e4721ec	t	t	0	0	0	0	2	0	0	f	1	2026-11-28 20:10:33.589037+00
659a150b-aa0f-469e-8c76-671d24ec1b33	ef562222-1580-4320-ab9d-936c5c7225e2	0045e02f-1649-4bc3-bf0c-664ab24f40fa	f	f	0	0	0	0	2	1	0	f	-3	2026-11-28 20:10:33.589037+00
586ceb66-7f35-4a29-a26e-940ff3f18944	ef562222-1580-4320-ab9d-936c5c7225e2	c9158a51-30a2-4f6c-951b-57453ff0b2f2	f	f	0	0	0	0	2	0	0	f	0	2026-11-28 20:10:33.589037+00
6b43f5e9-20db-4ac4-b34a-0f8aebd0bc78	ef562222-1580-4320-ab9d-936c5c7225e2	c804fbd2-7d84-4533-bcef-a76adfd51822	f	f	0	0	0	0	2	0	0	f	-1	2026-11-28 20:10:33.589037+00
dc468c2c-ecbd-4bfd-b767-2d5e0b21fb3f	ef562222-1580-4320-ab9d-936c5c7225e2	d8be6a03-a343-4c0b-ac40-f9a69959c161	f	f	0	0	0	0	2	0	0	f	0	2026-11-28 20:10:33.589037+00
246344dc-b5d3-4df6-9815-da3ce13119f7	ef562222-1580-4320-ab9d-936c5c7225e2	35e491b4-8aec-47fe-a812-3a4bad60ce6f	f	f	0	0	0	0	2	0	0	f	0	2026-11-28 20:10:33.589037+00
d0105961-b634-42e5-ba19-2b8d71c37a33	ef562222-1580-4320-ab9d-936c5c7225e2	7589f3a9-95e4-4502-8675-d68d9d3b4406	f	f	0	0	0	0	2	0	0	f	-1	2026-11-28 20:10:33.589037+00
5530eae2-226b-4543-a46d-5bf837a218fa	ef562222-1580-4320-ab9d-936c5c7225e2	81c5d207-6e95-4518-8157-ac2f87232ea7	f	f	0	0	0	0	2	0	0	f	-1	2026-11-28 20:10:33.589037+00
d0890da0-7d88-4e99-8be2-6ba0aac7eb9f	ef562222-1580-4320-ab9d-936c5c7225e2	2918f640-3f5b-48b0-b8ce-14a2377516fc	f	f	0	0	0	0	2	0	0	f	-1	2026-11-28 20:10:33.589037+00
2c249f5b-3000-415c-b2db-0ade08dc0f05	ef562222-1580-4320-ab9d-936c5c7225e2	ea6635ab-ba2d-4790-a141-dbeb7d998da4	f	f	0	0	0	0	2	0	0	f	-1	2026-11-28 20:10:33.589037+00
a563b5d9-433c-41a4-82bb-63b71707600f	f182c1f6-78c7-4d69-a9a8-3dff2634d098	98add4e9-3998-44e1-b099-b773f1a7e0ae	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
d343265b-70b0-4526-9f0b-fe7e47cfcb26	f182c1f6-78c7-4d69-a9a8-3dff2634d098	09deaf43-1b70-44af-878a-1f47bde22ff0	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
2c2b1cb6-d3a8-4111-a22b-d512032dda72	f182c1f6-78c7-4d69-a9a8-3dff2634d098	cb488de1-8149-46ab-9a2f-98ca275d48de	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
0eb44320-9651-4e91-805b-b5b7728cfa76	f182c1f6-78c7-4d69-a9a8-3dff2634d098	1a8603d0-855e-44cc-bf7f-be87e5c8cc58	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
58983651-e467-4ac6-a4ea-151b07773d7c	f182c1f6-78c7-4d69-a9a8-3dff2634d098	612479c2-ca4b-4e03-a5fc-6f08b2e6f835	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
449a2570-55f7-4916-a529-599f6792aa3e	f182c1f6-78c7-4d69-a9a8-3dff2634d098	224e42f6-20fe-4f44-85ee-9c044603d5b2	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
e030a187-b980-46a2-831a-fe1108a2c615	f182c1f6-78c7-4d69-a9a8-3dff2634d098	f6b5dbf6-406e-49d2-935f-adca36c7d0c0	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
a15380a7-351a-4525-9d5a-ac88b52c2403	f182c1f6-78c7-4d69-a9a8-3dff2634d098	c047274f-d9c3-48c9-ad48-a3b857c8bc11	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
3cbd0f14-42ee-40bc-a951-009a80a6b0cd	f182c1f6-78c7-4d69-a9a8-3dff2634d098	556dab78-6a93-4196-a850-3d8ccd19da1b	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
ccdcdf17-8673-42d9-bef3-b20ca5f84db8	f182c1f6-78c7-4d69-a9a8-3dff2634d098	24367909-27b4-4bf6-be99-8ba3c8e648e7	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
328aeeb0-b1e5-49f2-826f-ff7aa0a3b532	f182c1f6-78c7-4d69-a9a8-3dff2634d098	2b6d217d-a4e9-40f1-880b-8f5b1731c5dd	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
ab08e0dd-0fca-43b3-9d22-12b90cc9c600	f182c1f6-78c7-4d69-a9a8-3dff2634d098	380e0a50-d1bf-40e7-8d67-858c7b9beff6	f	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
483796e2-faf1-460b-9810-2e6eb122933e	f182c1f6-78c7-4d69-a9a8-3dff2634d098	8072d085-175f-4491-b5cc-b6726c254024	f	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
b6bff010-0434-479b-99a6-5a07f3ebdf68	f182c1f6-78c7-4d69-a9a8-3dff2634d098	aedc7878-f64d-4bac-94ce-1d67d199474b	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
aea40942-2fba-47a0-b098-60aeac2bd19c	f182c1f6-78c7-4d69-a9a8-3dff2634d098	d95190ef-daf0-458c-8f78-c7a19a939974	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
61e4bd9d-5f60-43fa-acb1-56580e3c3c66	f182c1f6-78c7-4d69-a9a8-3dff2634d098	49678b9e-3be6-4158-bdbc-7a45a2f73460	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
9d80b1d4-b258-4677-8a7f-ae39d4be8ddb	f182c1f6-78c7-4d69-a9a8-3dff2634d098	731ea81c-e6c0-48e5-b80d-dbcb1590c048	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
a06ee7b5-25ce-4217-be8e-bdcaf3d7de98	f182c1f6-78c7-4d69-a9a8-3dff2634d098	8537c846-3ee7-43d0-a54e-dc079900f765	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
168effc5-45ee-47f6-9bc4-3f6e810e5763	f182c1f6-78c7-4d69-a9a8-3dff2634d098	862328b1-32dd-479c-94eb-e4dfa196094b	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
6b5e1852-44df-46ba-8aa7-20f20f005f6a	f182c1f6-78c7-4d69-a9a8-3dff2634d098	3270e52d-e683-434e-992f-b09d846fc8d4	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
b76de49b-d3bb-46a8-8cd5-8db84957f6d1	f182c1f6-78c7-4d69-a9a8-3dff2634d098	36607dc6-0ab8-46e9-9b90-be5d65b9312e	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
54ecdaf1-ee7b-4830-b1ab-f74872c59633	f182c1f6-78c7-4d69-a9a8-3dff2634d098	d556c548-e1b5-41bb-86c7-7bb6aae4dd2c	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
82992af8-b0b0-461e-b45f-c730d3b296ac	f182c1f6-78c7-4d69-a9a8-3dff2634d098	03b73292-795a-49dc-b462-fa26e5e2741a	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
73b22303-dd99-4254-9ea8-7be467191520	f182c1f6-78c7-4d69-a9a8-3dff2634d098	9a2ddf96-586f-4c58-bd7d-078961c78791	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
e23a477d-881b-4610-b92b-be6999012e22	f182c1f6-78c7-4d69-a9a8-3dff2634d098	50cb1266-dd4e-4fd3-a3cc-b32bf94672db	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
772d9325-6b06-4b75-9586-ea4fb6ab3a5c	f182c1f6-78c7-4d69-a9a8-3dff2634d098	3340b1bf-5220-44c2-99d4-da383689bebb	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
09061972-70ff-4c12-9c8f-f4b504dcc331	f182c1f6-78c7-4d69-a9a8-3dff2634d098	d61993a4-d986-4aad-84b7-ad208f75eb67	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
d878fd0d-6111-42e1-b2c8-efb10fbcdda1	f182c1f6-78c7-4d69-a9a8-3dff2634d098	9f447a3f-6828-487e-bd76-056e8ccd90f1	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
f31de545-e7e6-4845-9806-822b7ccabe17	f182c1f6-78c7-4d69-a9a8-3dff2634d098	a78eff27-e00c-47bf-b2eb-67a743c98db4	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
d9b2d6ce-7ff4-46c8-ba90-c9cba709cb5a	f182c1f6-78c7-4d69-a9a8-3dff2634d098	99b96e6c-b332-46e6-ae04-1b2270a64dd6	t	t	0	0	0	0	0	0	0	f	0	2026-11-29 22:56:44.571776+00
\.


--
-- Data for Name: players; Type: TABLE DATA; Schema: app; Owner: -
--

COPY app.players (id, team_id, name, name_en, "position", price, status, photo_url, created_at) FROM stdin;
3270e52d-e683-434e-992f-b09d846fc8d4	4f9c62de-cf36-46e0-a92f-9813f1832a6e	فارس إبراهيم	Faris GK29	GK	4.3	available	\N	2026-11-28 20:10:33.06222+00
99b96e6c-b332-46e6-ae04-1b2270a64dd6	4f9c62de-cf36-46e0-a92f-9813f1832a6e	يوسف علي	Youssef GK29	GK	5.2	available	\N	2026-11-28 20:10:33.06222+00
2b6d217d-a4e9-40f1-880b-8f5b1731c5dd	4f9c62de-cf36-46e0-a92f-9813f1832a6e	زياد عبد الله	Ziyad DF29	DEF	3.6	available	\N	2026-11-28 20:10:33.06222+00
1a8603d0-855e-44cc-bf7f-be87e5c8cc58	4f9c62de-cf36-46e0-a92f-9813f1832a6e	باسم صالح	Bassam DF29	DEF	5.7	available	\N	2026-11-28 20:10:33.06222+00
556dab78-6a93-4196-a850-3d8ccd19da1b	4f9c62de-cf36-46e0-a92f-9813f1832a6e	خالد إبراهيم	Khaled DF29	DEF	5.4	available	\N	2026-11-28 20:10:33.06222+00
09deaf43-1b70-44af-878a-1f47bde22ff0	4f9c62de-cf36-46e0-a92f-9813f1832a6e	أنس مرجان	Anas DF29	DEF	6.3	available	\N	2026-11-28 20:10:33.06222+00
380e0a50-d1bf-40e7-8d67-858c7b9beff6	4f9c62de-cf36-46e0-a92f-9813f1832a6e	زياد كمال	Ziyad DF29	DEF	4.8	available	\N	2026-11-28 20:10:33.06222+00
8537c846-3ee7-43d0-a54e-dc079900f765	4f9c62de-cf36-46e0-a92f-9813f1832a6e	عمر صالح	Omar MF29	MID	6.8	available	\N	2026-11-28 20:10:33.06222+00
c047274f-d9c3-48c9-ad48-a3b857c8bc11	4f9c62de-cf36-46e0-a92f-9813f1832a6e	حسن مرجان	Hassan MF29	MID	7.4	available	\N	2026-11-28 20:10:33.06222+00
d61993a4-d986-4aad-84b7-ad208f75eb67	4f9c62de-cf36-46e0-a92f-9813f1832a6e	مرتضى علي	Murtada MF29	MID	7.9	available	\N	2026-11-28 20:10:33.06222+00
9a2ddf96-586f-4c58-bd7d-078961c78791	4f9c62de-cf36-46e0-a92f-9813f1832a6e	محمد عيسى	Mohammed MF29	MID	6.3	available	\N	2026-11-28 20:10:33.06222+00
8072d085-175f-4491-b5cc-b6726c254024	4f9c62de-cf36-46e0-a92f-9813f1832a6e	زياد ياسين	Ziyad MF29	MID	6.2	available	\N	2026-11-28 20:10:33.06222+00
d95190ef-daf0-458c-8f78-c7a19a939974	4f9c62de-cf36-46e0-a92f-9813f1832a6e	طارق نور	Tariq FW29	FWD	9.0	available	\N	2026-11-28 20:10:33.06222+00
9f447a3f-6828-487e-bd76-056e8ccd90f1	4f9c62de-cf36-46e0-a92f-9813f1832a6e	يوسف إبراهيم	Youssef FW29	FWD	6.0	available	\N	2026-11-28 20:10:33.06222+00
98add4e9-3998-44e1-b099-b773f1a7e0ae	4f9c62de-cf36-46e0-a92f-9813f1832a6e	أحمد الشمسي	Ahmed FW29	FWD	5.8	available	\N	2026-11-28 20:10:33.06222+00
731ea81c-e6c0-48e5-b80d-dbcb1590c048	0675714b-9d0f-46ca-b84e-b61461ba7981	عادل ياسين	Adel GK31	GK	4.5	available	\N	2026-11-28 20:10:33.06222+00
612479c2-ca4b-4e03-a5fc-6f08b2e6f835	0675714b-9d0f-46ca-b84e-b61461ba7981	بلال فهد	Bilal GK31	GK	4.9	available	\N	2026-11-28 20:10:33.06222+00
03b73292-795a-49dc-b462-fa26e5e2741a	0675714b-9d0f-46ca-b84e-b61461ba7981	فارس عيسى	Faris DF31	DEF	4.5	available	\N	2026-11-28 20:10:33.06222+00
50cb1266-dd4e-4fd3-a3cc-b32bf94672db	0675714b-9d0f-46ca-b84e-b61461ba7981	محمد نور	Mohammed DF31	DEF	6.4	available	\N	2026-11-28 20:10:33.06222+00
49678b9e-3be6-4158-bdbc-7a45a2f73460	0675714b-9d0f-46ca-b84e-b61461ba7981	طارق ياسين	Tariq DF31	DEF	6.3	available	\N	2026-11-28 20:10:33.06222+00
cb488de1-8149-46ab-9a2f-98ca275d48de	0675714b-9d0f-46ca-b84e-b61461ba7981	إيهاب عثمان	Ehab DF31	DEF	3.6	available	\N	2026-11-28 20:10:33.06222+00
36607dc6-0ab8-46e9-9b90-be5d65b9312e	0675714b-9d0f-46ca-b84e-b61461ba7981	فارس الشمسي	Faris DF31	DEF	5.0	available	\N	2026-11-28 20:10:33.06222+00
24367909-27b4-4bf6-be99-8ba3c8e648e7	0675714b-9d0f-46ca-b84e-b61461ba7981	خالد نور	Khaled MF31	MID	6.9	available	\N	2026-11-28 20:10:33.06222+00
f6b5dbf6-406e-49d2-935f-adca36c7d0c0	0675714b-9d0f-46ca-b84e-b61461ba7981	جمال عثمان	Jamal MF31	MID	6.8	available	\N	2026-11-28 20:10:33.06222+00
aedc7878-f64d-4bac-94ce-1d67d199474b	0675714b-9d0f-46ca-b84e-b61461ba7981	صديق فهد	Siddiq MF31	MID	4.8	available	\N	2026-11-28 20:10:33.06222+00
a78eff27-e00c-47bf-b2eb-67a743c98db4	0675714b-9d0f-46ca-b84e-b61461ba7981	يوسف الزكي	Youssef MF31	MID	5.5	available	\N	2026-11-28 20:10:33.06222+00
d556c548-e1b5-41bb-86c7-7bb6aae4dd2c	0675714b-9d0f-46ca-b84e-b61461ba7981	فارس صالح	Faris MF31	MID	6.6	available	\N	2026-11-28 20:10:33.06222+00
3340b1bf-5220-44c2-99d4-da383689bebb	0675714b-9d0f-46ca-b84e-b61461ba7981	مرتضى عبد الله	Murtada FW31	FWD	6.6	available	\N	2026-11-28 20:10:33.06222+00
224e42f6-20fe-4f44-85ee-9c044603d5b2	0675714b-9d0f-46ca-b84e-b61461ba7981	بلال ياسين	Bilal FW31	FWD	6.7	available	\N	2026-11-28 20:10:33.06222+00
862328b1-32dd-479c-94eb-e4dfa196094b	0675714b-9d0f-46ca-b84e-b61461ba7981	عمر مرجان	Omar FW31	FWD	5.9	available	\N	2026-11-28 20:10:33.06222+00
d2e77ef3-802b-4c42-aa17-1e7814c59aae	2e8d628b-1580-4535-a8d5-82a26e1857aa	باسم علي	Bassam GK32	GK	4.9	available	\N	2026-11-28 20:10:33.06222+00
278f178b-7c50-46ff-9262-0abb0525b04a	2e8d628b-1580-4535-a8d5-82a26e1857aa	طارق نور	Tariq GK32	GK	5.2	available	\N	2026-11-28 20:10:33.06222+00
9ffec31e-d627-423f-ba77-d6c3b3e412ec	2e8d628b-1580-4535-a8d5-82a26e1857aa	جمال مرجان	Jamal DF32	DEF	5.8	available	\N	2026-11-28 20:10:33.06222+00
1681ed04-d657-4e77-92ff-e09a5df168af	2e8d628b-1580-4535-a8d5-82a26e1857aa	عمر كمال	Omar DF32	DEF	6.0	available	\N	2026-11-28 20:10:33.06222+00
e7ba3aaf-de89-4fc3-9cb7-7af252e3153a	2e8d628b-1580-4535-a8d5-82a26e1857aa	سيف علي	Saif DF32	DEF	4.2	available	\N	2026-11-28 20:10:33.06222+00
d6e8ba51-1717-415c-b790-0220a0ec7d77	2e8d628b-1580-4535-a8d5-82a26e1857aa	وليد حسن	Walid DF32	DEF	6.2	available	\N	2026-11-28 20:10:33.06222+00
b8642f17-31e4-440c-9378-b256cf1812b1	2e8d628b-1580-4535-a8d5-82a26e1857aa	جمال عيسى	Jamal DF32	DEF	5.8	available	\N	2026-11-28 20:10:33.06222+00
8506c220-afca-4b69-b5e0-c908f0393a93	2e8d628b-1580-4535-a8d5-82a26e1857aa	بلال كمال	Bilal MF32	MID	5.8	available	\N	2026-11-28 20:10:33.06222+00
935682fa-1cd0-4550-9342-b8ba4f03aeea	2e8d628b-1580-4535-a8d5-82a26e1857aa	عادل حسن	Adel MF32	MID	6.6	available	\N	2026-11-28 20:10:33.06222+00
964ff029-3dfd-49b1-9ee5-9d1e1e7e55ad	2e8d628b-1580-4535-a8d5-82a26e1857aa	إيهاب نور	Ehab MF32	MID	4.9	available	\N	2026-11-28 20:10:33.06222+00
9ffe1e68-f172-42f5-a15a-51909e7ed5ee	2e8d628b-1580-4535-a8d5-82a26e1857aa	خالد عثمان	Khaled MF32	MID	6.3	available	\N	2026-11-28 20:10:33.06222+00
4fe7c5ac-cab4-43ed-8a6c-d0358fc69770	2e8d628b-1580-4535-a8d5-82a26e1857aa	جمال فهد	Jamal MF32	MID	5.5	available	\N	2026-11-28 20:10:33.06222+00
cacea7de-7c04-48c2-86ec-a51c2a050334	2e8d628b-1580-4535-a8d5-82a26e1857aa	أنس الشمسي	Anas FW32	FWD	7.1	available	\N	2026-11-28 20:10:33.06222+00
edbcc6b1-0aaa-4110-9af8-ae153c10e6b1	2e8d628b-1580-4535-a8d5-82a26e1857aa	طارق علي	Tariq FW32	FWD	7.0	available	\N	2026-11-28 20:10:33.06222+00
8b98124d-6063-4eac-ba8f-d73010c0d85e	2e8d628b-1580-4535-a8d5-82a26e1857aa	يوسف الزكي	Youssef FW32	FWD	5.5	available	\N	2026-11-28 20:10:33.06222+00
81c5d207-6e95-4518-8157-ac2f87232ea7	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	أحمد صالح	Ahmed GK33	GK	4.6	available	\N	2026-11-28 20:10:33.06222+00
ea6635ab-ba2d-4790-a141-dbeb7d998da4	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	سيف كمال	Saif GK33	GK	3.7	available	\N	2026-11-28 20:10:33.06222+00
3208c8b4-1e78-4c37-a903-4a4371a6ed35	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	عادل الزكي	Adel DF33	DEF	6.3	available	\N	2026-11-28 20:10:33.06222+00
0045e02f-1649-4bc3-bf0c-664ab24f40fa	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	يوسف عبد الله	Youssef DF33	DEF	5.9	available	\N	2026-11-28 20:10:33.06222+00
c804fbd2-7d84-4533-bcef-a76adfd51822	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	مرتضى صالح	Murtada DF33	DEF	5.5	available	\N	2026-11-28 20:10:33.06222+00
2918f640-3f5b-48b0-b8ce-14a2377516fc	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	رامي إبراهيم	Rami DF33	DEF	3.7	available	\N	2026-11-28 20:10:33.06222+00
7589f3a9-95e4-4502-8675-d68d9d3b4406	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	عادل مرجان	Adel DF33	DEF	5.1	available	\N	2026-11-28 20:10:33.06222+00
c24fb918-45cd-4a73-b888-a8345e4721ec	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	طارق عبد الله	Tariq MF33	MID	6.2	available	\N	2026-11-28 20:10:33.06222+00
ce3fc2f9-c484-4a85-86f7-9067b80efa78	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	باسم إبراهيم	Bassam MF33	MID	7.8	available	\N	2026-11-28 20:10:33.06222+00
006608d0-14b9-42e7-af20-e796dcfe12e3	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	وليد كمال	Walid MF33	MID	6.3	available	\N	2026-11-28 20:10:33.06222+00
d8be6a03-a343-4c0b-ac40-f9a69959c161	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	بلال حسن	Bilal MF33	MID	5.5	available	\N	2026-11-28 20:10:33.06222+00
35e491b4-8aec-47fe-a812-3a4bad60ce6f	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	عادل نور	Adel MF33	MID	5.4	available	\N	2026-11-28 20:10:33.06222+00
c9158a51-30a2-4f6c-951b-57453ff0b2f2	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	صديق عيسى	Siddiq FW33	FWD	5.9	available	\N	2026-11-28 20:10:33.06222+00
a9b54261-572d-4683-912b-263c37c07278	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	سيف صالح	Saif FW33	FWD	7.8	available	\N	2026-11-28 20:10:33.06222+00
e22b3394-5db8-4ac1-b498-f2b8848bec64	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	خالد عثمان	Khaled FW33	FWD	7.4	available	\N	2026-11-28 20:10:33.06222+00
99842b93-298d-480d-bb1b-b04499608364	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	محمد فهد	Mohammed GK34	GK	5.4	available	\N	2026-11-28 20:10:33.06222+00
e0e55403-b6e3-40c1-812f-4a718a1fb1e5	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	مرتضى عبد الله	Murtada GK34	GK	3.6	available	\N	2026-11-28 20:10:33.06222+00
d5f2a1db-250c-4981-8442-bf332098695b	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	باسم عثمان	Bassam DF34	DEF	4.5	available	\N	2026-11-28 20:10:33.06222+00
67b8f596-8dda-48dc-923e-fa950f852ded	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	خالد الشمسي	Khaled DF34	DEF	4.9	available	\N	2026-11-28 20:10:33.06222+00
822aac1b-11e5-43b0-9e77-b7dce2c6827e	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	أنس فهد	Anas DF34	DEF	5.7	available	\N	2026-11-28 20:10:33.06222+00
7f6101c4-b011-4937-a757-80421ebd4a41	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	زياد الطيب	Ziyad DF34	DEF	5.3	available	\N	2026-11-28 20:10:33.06222+00
5f161480-bc78-499b-b623-08250809d681	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	باسم الزكي	Bassam DF34	DEF	6.4	available	\N	2026-11-28 20:10:33.06222+00
d8eef784-045b-4641-a777-29c14e61ad50	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	سيف الشمسي	Saif MF34	MID	5.5	available	\N	2026-11-28 20:10:33.06222+00
e6efb8e5-af46-4930-9c25-0c41986a5dab	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	أحمد الطيب	Ahmed MF34	MID	5.1	available	\N	2026-11-28 20:10:33.06222+00
78242cb1-22db-4700-abd2-a6207a734769	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	رامي عبد الله	Rami MF34	MID	5.5	available	\N	2026-11-28 20:10:33.06222+00
0b65b4a6-3a25-4e37-be8e-d851d95dfc55	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	طارق إبراهيم	Tariq MF34	MID	4.7	available	\N	2026-11-28 20:10:33.06222+00
e05c8416-6226-4a95-bddc-d02a308fff09	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	باسم كمال	Bassam MF34	MID	6.4	available	\N	2026-11-28 20:10:33.06222+00
ae86cc35-36cb-4182-9a66-c3f31f661316	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	إيهاب مرجان	Ehab FW34	FWD	6.6	available	\N	2026-11-28 20:10:33.06222+00
e58d0bcf-8c01-409c-9782-0f3284bc83f3	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	مرتضى فهد	Murtada FW34	FWD	5.2	available	\N	2026-11-28 20:10:33.06222+00
ee72635f-89e0-4b29-a041-e5add7d048cb	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	بلال حسن	Bilal FW34	FWD	8.5	available	\N	2026-11-28 20:10:33.06222+00
7d7ee64e-f28b-497f-9508-8202719f8401	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	عمر نور	Omar GK35	GK	3.8	available	\N	2026-11-28 20:10:33.06222+00
a99799ea-d261-4462-988e-752e9ad14add	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	أنس الشمسي	Anas GK35	GK	4.7	available	\N	2026-11-28 20:10:33.06222+00
ac0de68f-4759-41cf-b670-599ecf17a063	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	أحمد حسن	Ahmed DF35	DEF	6.4	available	\N	2026-11-28 20:10:33.06222+00
8054df33-2708-4915-8982-fd579011809f	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	بلال عيسى	Bilal DF35	DEF	6.1	available	\N	2026-11-28 20:10:33.06222+00
0ecf5599-b4db-4477-b100-ad887e81c843	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	صديق نور	Siddiq DF35	DEF	4.7	available	\N	2026-11-28 20:10:33.06222+00
d8bb4f2f-cf97-417f-a743-255cab697dac	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	حسن ياسين	Hassan DF35	DEF	5.0	available	\N	2026-11-28 20:10:33.06222+00
8bcd5b8e-a5d8-45a9-8b4a-685a36d1ce6a	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	أحمد عثمان	Ahmed DF35	DEF	6.1	available	\N	2026-11-28 20:10:33.06222+00
42a93698-62b9-4318-b4bd-9a13c25ad937	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	مرتضى عيسى	Murtada MF35	MID	4.6	available	\N	2026-11-28 20:10:33.06222+00
0771306b-c0d8-4da9-a7fa-0e6868485d25	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	محمد ياسين	Mohammed MF35	MID	5.3	available	\N	2026-11-28 20:10:33.06222+00
09b94b98-ffed-499b-992c-cb40191c6526	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	زياد الشمسي	Ziyad MF35	MID	7.4	available	\N	2026-11-28 20:10:33.06222+00
e433e216-8103-4826-8121-7a67341f43de	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	سيف الطيب	Saif MF35	MID	6.0	available	\N	2026-11-28 20:10:33.06222+00
3038603d-04cb-416c-bd5d-fa198bf69ae6	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	أحمد عبد الله	Ahmed MF35	MID	6.3	available	\N	2026-11-28 20:10:33.06222+00
1c60d278-a222-411d-ad84-f520aa89bb7a	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	وليد الزكي	Walid FW35	FWD	7.7	available	\N	2026-11-28 20:10:33.06222+00
add6d720-26fa-4f0c-a629-eb8b1293ac29	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	أنس نور	Anas FW35	FWD	9.2	available	\N	2026-11-28 20:10:33.06222+00
171418f3-5418-418d-b841-1479537b6c5d	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	طارق إبراهيم	Tariq FW35	FWD	5.6	available	\N	2026-11-28 20:10:33.06222+00
31f2dbda-6446-476a-8b87-f04653ffcaeb	72f9fe7e-282a-441a-80ae-243299a94a75	تاج السر حاج حمد	Jamal GK30	GK	4.0	available	\N	2026-11-28 20:10:33.06222+00
e32e5b5f-56e5-4f4a-bfcf-5758690f3ed7	72f9fe7e-282a-441a-80ae-243299a94a75	أمجد عز الدين	Khaled GK30	GK	4.3	available	\N	2026-11-28 20:10:33.06222+00
f54fb3e7-c41f-4c09-8123-8193bbbb7de0	72f9fe7e-282a-441a-80ae-243299a94a75	العاقب يوسف	\N	GK	4.5	available	\N	2026-12-04 20:02:44.754501+00
813a99e0-a6b8-41ba-9b4f-599009171fce	72f9fe7e-282a-441a-80ae-243299a94a75	علاء الدين الخليفة	Hassan DF30	DEF	5.8	available	\N	2026-11-28 20:10:33.06222+00
630c3890-c124-4438-842a-d79a5b50b984	72f9fe7e-282a-441a-80ae-243299a94a75	يوسف العشاي	Ahmed DF30	DEF	5.4	available	\N	2026-11-28 20:10:33.06222+00
2dfb9c29-309b-44ed-b210-f02a52e736d8	72f9fe7e-282a-441a-80ae-243299a94a75	محمد بشير	Bilal DF30	DEF	4.5	available	\N	2026-11-28 20:10:33.06222+00
46870b84-1be4-46b0-956a-b530e13ef4a2	72f9fe7e-282a-441a-80ae-243299a94a75	قصي أسامة	Siddiq DF30	DEF	5.0	available	\N	2026-11-28 20:10:33.06222+00
86eca233-c321-4353-98b3-a57d4ed51653	72f9fe7e-282a-441a-80ae-243299a94a75	مصطفى صلاح الدين	Hassan DF30	DEF	6.0	available	\N	2026-11-28 20:10:33.06222+00
d4efb4b5-dc0f-437f-8496-0b5d046f4647	72f9fe7e-282a-441a-80ae-243299a94a75	إبراهيم الحاج	\N	DEF	4.8	available	\N	2026-12-04 20:02:44.754501+00
3619772e-480f-4c81-94fb-6488546c21f4	72f9fe7e-282a-441a-80ae-243299a94a75	آصف عبد الله	Faris MF30	MID	5.0	available	\N	2026-11-28 20:10:33.06222+00
649f45ed-3c74-4bc4-8e18-d8bd65903404	72f9fe7e-282a-441a-80ae-243299a94a75	مازن عمر	Omar MF30	MID	5.6	available	\N	2026-11-28 20:10:33.06222+00
876e6797-62ab-43f7-8087-4b5a60695cf2	72f9fe7e-282a-441a-80ae-243299a94a75	محمد عبده	Hassan MF30	MID	6.2	available	\N	2026-11-28 20:10:33.06222+00
4234498a-44dc-4543-9a2a-4107e9d27234	72f9fe7e-282a-441a-80ae-243299a94a75	باسل الجيلي	Saif FW30	FWD	6.8	available	\N	2026-11-28 20:10:33.06222+00
aa9f3541-0387-438a-beea-f4202b31cb35	72f9fe7e-282a-441a-80ae-243299a94a75	بدر الزمان جعفر	Khaled FW30	FWD	7.5	available	\N	2026-11-28 20:10:33.06222+00
3e53697c-3868-483e-b3f9-72929c0db758	72f9fe7e-282a-441a-80ae-243299a94a75	فارس عبد السلام	Mohammed FW30	FWD	6.0	available	\N	2026-11-28 20:10:33.06222+00
0ebad039-5814-488d-ae8b-1023a370baf5	72f9fe7e-282a-441a-80ae-243299a94a75	علي عثمان	\N	FWD	9.0	available	\N	2026-12-04 20:02:44.754501+00
6716860f-2676-401a-b456-fa23d664c052	72f9fe7e-282a-441a-80ae-243299a94a75	أمجد إسماعيل	\N	FWD	10.0	available	\N	2026-12-04 20:02:44.754501+00
e840f564-a629-4eab-870e-c117eb9f54e2	72f9fe7e-282a-441a-80ae-243299a94a75	حسن عجورة	Anas MF30	MID	7.0	available	\N	2026-11-28 20:10:33.06222+00
be63b9a2-6161-4457-b2b5-477ebeb50cf5	72f9fe7e-282a-441a-80ae-243299a94a75	أنس صالح	Youssef MF30	MID	4.7	unavailable	\N	2026-11-28 20:10:33.06222+00
3cde0e48-33b2-4cb9-8f48-82131f44b864	72f9fe7e-282a-441a-80ae-243299a94a75	مزمل عمر	\N	FWD	8.2	available	\N	2026-11-29 22:39:27.462654+00
\.


--
-- Data for Name: profiles; Type: TABLE DATA; Schema: app; Owner: -
--

COPY app.profiles (id, username, display_name, batch, role, language, avatar_url, created_at, updated_at) FROM stdin;
0c96ff1a-6312-47eb-a825-a796a373a93b	MOMO	MOMO	28	manager	ar	\N	2026-11-28 20:10:31.843963+00	2026-11-28 20:10:31.843963+00
835998fa-d9d2-47ee-8e64-1d90498f325f	demo_1	د. اختبار 1	29	manager	ar	\N	2026-11-28 20:10:33.577552+00	2026-11-28 20:10:33.577552+00
b43ea217-03ec-449b-a21a-ab60b4ccda79	demo_2	د. اختبار 2	30	manager	ar	\N	2026-11-28 20:10:33.577552+00	2026-11-28 20:10:33.577552+00
762ef263-6401-433a-9f10-49b71184f107	demo_3	د. اختبار 3	31	manager	ar	\N	2026-11-28 20:10:33.577552+00	2026-11-28 20:10:33.577552+00
f14eb7e3-a99b-40d0-b609-ba4411e4c07d	demo_4	د. اختبار 4	32	manager	ar	\N	2026-11-28 20:10:33.577552+00	2026-11-28 20:10:33.577552+00
41b41cce-40fc-4c80-8266-8e046c7d5993	demo_5	د. اختبار 5	33	manager	ar	\N	2026-11-28 20:10:33.577552+00	2026-11-28 20:10:33.577552+00
c421e98d-498b-4306-82e9-9d92fe894bf2	admin	Admin	كادر	admin	ar	\N	2026-11-29 22:29:43.628684+00	2026-11-29 22:29:43.628684+00
\.


--
-- Data for Name: real_teams; Type: TABLE DATA; Schema: app; Owner: -
--

COPY app.real_teams (id, name, name_en, short_code, logo_url, created_at) FROM stdin;
4f9c62de-cf36-46e0-a92f-9813f1832a6e	دفعة 29	Batch 29	B29	\N	2026-11-28 20:10:33.06222+00
72f9fe7e-282a-441a-80ae-243299a94a75	دفعة 30	Batch 30	B30	\N	2026-11-28 20:10:33.06222+00
0675714b-9d0f-46ca-b84e-b61461ba7981	دفعة 31	Batch 31	B31	\N	2026-11-28 20:10:33.06222+00
2e8d628b-1580-4535-a8d5-82a26e1857aa	دفعة 32	Batch 32	B32	\N	2026-11-28 20:10:33.06222+00
b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	دفعة 33	Batch 33	B33	\N	2026-11-28 20:10:33.06222+00
8bdd1c77-562f-4cfe-b5a1-89728d2d99de	دفعة 34	Batch 34	B34	\N	2026-11-28 20:10:33.06222+00
72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	دفعة 35	Batch 35	B35	\N	2026-11-28 20:10:33.06222+00
\.


--
-- Data for Name: scoring_rules; Type: TABLE DATA; Schema: app; Owner: -
--

COPY app.scoring_rules (key, label, points) FROM stdin;
gk_goal	هدف (حارس) / Goal (GK)	6
def_goal	هدف (دفاع) / Goal (DEF)	6
mid_goal	هدف (وسط) / Goal (MID)	5
fwd_goal	هدف (هجوم) / Goal (FWD)	4
clean_sheet_gk	شباك نظيفة (حارس) / Clean sheet (GK)	4
clean_sheet_def	شباك نظيفة (دفاع) / Clean sheet (DEF)	4
assist	صناعة / Assist	3
motm	رجل المباراة / MOTM	3
appearance	مشاركة / Appearance	1
saves_per3	كل 3 تصديات (حارس) / 3 saves (GK)	1
clean_sheet_mid	شباك نظيفة (وسط) / Clean sheet (MID)	1
own_goal	هدف عكسي / Own goal	0
conceded_per2	كل هدفين في مرماه (حارس/دفاع) / 2 conceded	-1
yellow	بطاقة صفراء / Yellow card	-2
red	بطاقة حمراء / Red card	-5
\.


--
-- Data for Name: settings; Type: TABLE DATA; Schema: app; Owner: -
--

COPY app.settings (key, value) FROM stdin;
transfer_hit	4
free_transfer_cap	5
\.


--
-- Data for Name: squad_players; Type: TABLE DATA; Schema: app; Owner: -
--

COPY app.squad_players (id, entry_id, player_id, purchased_price, purchased_gw, created_at) FROM stdin;
37068684-85f9-4dd5-97d3-321a607fd73b	209777d6-d243-4b03-afc7-9d7655f888e3	e0e55403-b6e3-40c1-812f-4a718a1fb1e5	3.6	1	2026-11-28 20:10:33.589037+00
b3940738-8531-40f8-9385-6aaf00ae6038	209777d6-d243-4b03-afc7-9d7655f888e3	ea6635ab-ba2d-4790-a141-dbeb7d998da4	3.7	1	2026-11-28 20:10:33.589037+00
d74cf928-784b-4998-92a8-b563b09cbc77	209777d6-d243-4b03-afc7-9d7655f888e3	2b6d217d-a4e9-40f1-880b-8f5b1731c5dd	3.6	1	2026-11-28 20:10:33.589037+00
aa16cbb1-0310-4ad8-a2bf-f7f6a2459ebe	209777d6-d243-4b03-afc7-9d7655f888e3	cb488de1-8149-46ab-9a2f-98ca275d48de	3.6	1	2026-11-28 20:10:33.589037+00
15d0009a-2cf5-43be-8467-245d8d35df5a	209777d6-d243-4b03-afc7-9d7655f888e3	2918f640-3f5b-48b0-b8ce-14a2377516fc	3.7	1	2026-11-28 20:10:33.589037+00
354cfa99-522b-4a8d-a261-4e9aceaa30ef	209777d6-d243-4b03-afc7-9d7655f888e3	e7ba3aaf-de89-4fc3-9cb7-7af252e3153a	4.2	1	2026-11-28 20:10:33.589037+00
429bc516-bf32-4790-8564-daeb50c635fc	209777d6-d243-4b03-afc7-9d7655f888e3	813a99e0-a6b8-41ba-9b4f-599009171fce	4.4	1	2026-11-28 20:10:33.589037+00
8cea5eda-54c0-418d-928f-845340b3b479	209777d6-d243-4b03-afc7-9d7655f888e3	42a93698-62b9-4318-b4bd-9a13c25ad937	4.6	1	2026-11-28 20:10:33.589037+00
22371a6e-3ede-4c3f-8e64-565765053ad5	209777d6-d243-4b03-afc7-9d7655f888e3	0b65b4a6-3a25-4e37-be8e-d851d95dfc55	4.7	1	2026-11-28 20:10:33.589037+00
242a51e1-c53c-42e5-b41d-f5502b1db456	209777d6-d243-4b03-afc7-9d7655f888e3	e840f564-a629-4eab-870e-c117eb9f54e2	4.7	1	2026-11-28 20:10:33.589037+00
27a26817-6110-487e-92f0-be33a3d408cd	209777d6-d243-4b03-afc7-9d7655f888e3	aedc7878-f64d-4bac-94ce-1d67d199474b	4.8	1	2026-11-28 20:10:33.589037+00
7f643de1-729d-4b79-a6d3-2140e0880d97	209777d6-d243-4b03-afc7-9d7655f888e3	964ff029-3dfd-49b1-9ee5-9d1e1e7e55ad	4.9	1	2026-11-28 20:10:33.589037+00
d4f54e22-4295-479b-8c20-0e23ce47c62a	209777d6-d243-4b03-afc7-9d7655f888e3	e58d0bcf-8c01-409c-9782-0f3284bc83f3	5.2	1	2026-11-28 20:10:33.589037+00
472ba5db-e9ee-4658-bab6-d3a340fcb660	209777d6-d243-4b03-afc7-9d7655f888e3	8b98124d-6063-4eac-ba8f-d73010c0d85e	5.5	1	2026-11-28 20:10:33.589037+00
932c82b5-4906-4976-b9f9-505c3d1f2024	209777d6-d243-4b03-afc7-9d7655f888e3	171418f3-5418-418d-b841-1479537b6c5d	5.6	1	2026-11-28 20:10:33.589037+00
7360920b-6426-469a-af0c-c93b47f6dfc0	62748826-5b5c-44d6-8918-ce6b10d3fed2	31f2dbda-6446-476a-8b87-f04653ffcaeb	4.3	2	2026-11-29 22:07:20.910772+00
eb241003-7295-4cea-8423-f60cc05ea228	3b2e0224-71a8-421a-9888-21651edb52b8	e0e55403-b6e3-40c1-812f-4a718a1fb1e5	3.6	1	2026-11-28 20:10:34.251916+00
240efafa-2a73-4830-9edd-f285363b1dfd	3b2e0224-71a8-421a-9888-21651edb52b8	ea6635ab-ba2d-4790-a141-dbeb7d998da4	3.7	1	2026-11-28 20:10:34.251916+00
e87f9f67-93ee-4808-9ea0-6d5f670b8527	3b2e0224-71a8-421a-9888-21651edb52b8	2b6d217d-a4e9-40f1-880b-8f5b1731c5dd	3.6	1	2026-11-28 20:10:34.251916+00
6d6ebeeb-3b43-48c6-aa07-f6eb439c146b	3b2e0224-71a8-421a-9888-21651edb52b8	cb488de1-8149-46ab-9a2f-98ca275d48de	3.6	1	2026-11-28 20:10:34.251916+00
9f503dd9-5147-4c93-8e79-a97d581470a5	3b2e0224-71a8-421a-9888-21651edb52b8	2918f640-3f5b-48b0-b8ce-14a2377516fc	3.7	1	2026-11-28 20:10:34.251916+00
255bc752-a12e-4e8a-9ecd-e249424fd26c	3b2e0224-71a8-421a-9888-21651edb52b8	e7ba3aaf-de89-4fc3-9cb7-7af252e3153a	4.2	1	2026-11-28 20:10:34.251916+00
a82d27b0-8e86-4d00-a07f-9b4f3dcbc075	3b2e0224-71a8-421a-9888-21651edb52b8	813a99e0-a6b8-41ba-9b4f-599009171fce	4.4	1	2026-11-28 20:10:34.251916+00
ab953832-6196-47fc-bbac-59f04f6d8708	3b2e0224-71a8-421a-9888-21651edb52b8	42a93698-62b9-4318-b4bd-9a13c25ad937	4.6	1	2026-11-28 20:10:34.251916+00
ef3e8b40-4862-4812-9604-ceacda331eb5	3b2e0224-71a8-421a-9888-21651edb52b8	0b65b4a6-3a25-4e37-be8e-d851d95dfc55	4.7	1	2026-11-28 20:10:34.251916+00
0a61d2cd-56fb-4204-95d3-1882bc688630	3b2e0224-71a8-421a-9888-21651edb52b8	e840f564-a629-4eab-870e-c117eb9f54e2	4.7	1	2026-11-28 20:10:34.251916+00
ae314746-d307-43fa-a46a-b16337160061	3b2e0224-71a8-421a-9888-21651edb52b8	aedc7878-f64d-4bac-94ce-1d67d199474b	4.8	1	2026-11-28 20:10:34.251916+00
1b4cc9dc-154e-408a-8bef-0242650656f9	3b2e0224-71a8-421a-9888-21651edb52b8	964ff029-3dfd-49b1-9ee5-9d1e1e7e55ad	4.9	1	2026-11-28 20:10:34.251916+00
ef9ec106-b2c3-436a-b314-623cb428a9b7	3b2e0224-71a8-421a-9888-21651edb52b8	e58d0bcf-8c01-409c-9782-0f3284bc83f3	5.2	1	2026-11-28 20:10:34.251916+00
a9fa0fb3-6fd7-42d0-9d85-f06efcaca1fb	3b2e0224-71a8-421a-9888-21651edb52b8	8b98124d-6063-4eac-ba8f-d73010c0d85e	5.5	1	2026-11-28 20:10:34.251916+00
c3972df4-04c0-4a39-9775-c3f5cc2d0c8c	3b2e0224-71a8-421a-9888-21651edb52b8	171418f3-5418-418d-b841-1479537b6c5d	5.6	1	2026-11-28 20:10:34.251916+00
3e246303-1b8f-4009-b7ad-cf18b5aaf2ff	12aba60f-cfd0-496e-9899-dce443474ffa	e0e55403-b6e3-40c1-812f-4a718a1fb1e5	3.6	1	2026-11-28 20:10:34.251916+00
150097d0-d0b7-4e4d-a31d-28b027db53c9	12aba60f-cfd0-496e-9899-dce443474ffa	ea6635ab-ba2d-4790-a141-dbeb7d998da4	3.7	1	2026-11-28 20:10:34.251916+00
e51b70fa-8375-434d-b1a7-df38c75470ef	12aba60f-cfd0-496e-9899-dce443474ffa	2b6d217d-a4e9-40f1-880b-8f5b1731c5dd	3.6	1	2026-11-28 20:10:34.251916+00
98a2e85a-ea02-4fee-a25d-14437c8687dd	12aba60f-cfd0-496e-9899-dce443474ffa	cb488de1-8149-46ab-9a2f-98ca275d48de	3.6	1	2026-11-28 20:10:34.251916+00
78127494-def9-410a-adc3-fb34cbf0ce25	12aba60f-cfd0-496e-9899-dce443474ffa	2918f640-3f5b-48b0-b8ce-14a2377516fc	3.7	1	2026-11-28 20:10:34.251916+00
01ac98ea-a805-456d-809f-e30a8640f9e7	12aba60f-cfd0-496e-9899-dce443474ffa	e7ba3aaf-de89-4fc3-9cb7-7af252e3153a	4.2	1	2026-11-28 20:10:34.251916+00
576cb48f-7d75-42bb-8ebb-8a4642248183	12aba60f-cfd0-496e-9899-dce443474ffa	813a99e0-a6b8-41ba-9b4f-599009171fce	4.4	1	2026-11-28 20:10:34.251916+00
09e220fc-f850-4159-b586-de2961ff82d1	12aba60f-cfd0-496e-9899-dce443474ffa	42a93698-62b9-4318-b4bd-9a13c25ad937	4.6	1	2026-11-28 20:10:34.251916+00
8352e222-1056-40e8-b5ea-604a9564af88	12aba60f-cfd0-496e-9899-dce443474ffa	0b65b4a6-3a25-4e37-be8e-d851d95dfc55	4.7	1	2026-11-28 20:10:34.251916+00
320785cf-1ba6-447f-a084-5e10872361bf	12aba60f-cfd0-496e-9899-dce443474ffa	e840f564-a629-4eab-870e-c117eb9f54e2	4.7	1	2026-11-28 20:10:34.251916+00
e2c558f7-88ba-4d83-aa1f-9094f4c57820	12aba60f-cfd0-496e-9899-dce443474ffa	aedc7878-f64d-4bac-94ce-1d67d199474b	4.8	1	2026-11-28 20:10:34.251916+00
4caef777-31da-4eed-9cd5-421262f3cd3a	12aba60f-cfd0-496e-9899-dce443474ffa	964ff029-3dfd-49b1-9ee5-9d1e1e7e55ad	4.9	1	2026-11-28 20:10:34.251916+00
9383b8c6-ec30-4b47-a16c-d7b9db5b3fd4	12aba60f-cfd0-496e-9899-dce443474ffa	e58d0bcf-8c01-409c-9782-0f3284bc83f3	5.2	1	2026-11-28 20:10:34.251916+00
ff6d4cb7-2675-4766-b70f-bf505df698b5	12aba60f-cfd0-496e-9899-dce443474ffa	8b98124d-6063-4eac-ba8f-d73010c0d85e	5.5	1	2026-11-28 20:10:34.251916+00
985eb1d2-98f6-4cc9-a4d1-235297de0c97	12aba60f-cfd0-496e-9899-dce443474ffa	171418f3-5418-418d-b841-1479537b6c5d	5.6	1	2026-11-28 20:10:34.251916+00
065a16ba-0e23-4475-804f-c5db2b298279	c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	e0e55403-b6e3-40c1-812f-4a718a1fb1e5	3.6	1	2026-11-28 20:10:34.251916+00
1616362a-4128-4da7-bea2-de0c7e056689	c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	ea6635ab-ba2d-4790-a141-dbeb7d998da4	3.7	1	2026-11-28 20:10:34.251916+00
c30ed865-9f86-4856-9a9a-96f1e3d227f1	c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	2b6d217d-a4e9-40f1-880b-8f5b1731c5dd	3.6	1	2026-11-28 20:10:34.251916+00
ea7d56cd-5523-43d9-a6b3-c431a313441b	c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	cb488de1-8149-46ab-9a2f-98ca275d48de	3.6	1	2026-11-28 20:10:34.251916+00
8e164fc9-a250-429d-9815-f438bf424213	c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	2918f640-3f5b-48b0-b8ce-14a2377516fc	3.7	1	2026-11-28 20:10:34.251916+00
f0f5e4b9-1c24-42b5-933c-d0dce414cf18	c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	e7ba3aaf-de89-4fc3-9cb7-7af252e3153a	4.2	1	2026-11-28 20:10:34.251916+00
7239e2f7-e787-42e1-bd1f-d934523d5d97	c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	813a99e0-a6b8-41ba-9b4f-599009171fce	4.4	1	2026-11-28 20:10:34.251916+00
8c662c09-9aad-4a4b-8e77-6865dca526ed	c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	42a93698-62b9-4318-b4bd-9a13c25ad937	4.6	1	2026-11-28 20:10:34.251916+00
8af17111-828f-470b-94e9-68323401dc9e	c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	0b65b4a6-3a25-4e37-be8e-d851d95dfc55	4.7	1	2026-11-28 20:10:34.251916+00
58f3d66a-e7f8-47b6-85c5-b85537341475	c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	e840f564-a629-4eab-870e-c117eb9f54e2	4.7	1	2026-11-28 20:10:34.251916+00
103bdc9a-244d-479c-91ae-d21a5940f66d	c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	aedc7878-f64d-4bac-94ce-1d67d199474b	4.8	1	2026-11-28 20:10:34.251916+00
ec56cf3e-268e-4c47-a53b-41f08cf2a6b3	c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	964ff029-3dfd-49b1-9ee5-9d1e1e7e55ad	4.9	1	2026-11-28 20:10:34.251916+00
bd0ce0ff-5be1-4889-9922-d2252c457e87	c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	e58d0bcf-8c01-409c-9782-0f3284bc83f3	5.2	1	2026-11-28 20:10:34.251916+00
202e91ec-c12a-4648-9867-a764e58158cf	c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	8b98124d-6063-4eac-ba8f-d73010c0d85e	5.5	1	2026-11-28 20:10:34.251916+00
e896b21c-6d9d-4125-b414-995e971f7dd9	c7840ade-b103-4ea2-b0c6-0a67ccfa01fb	171418f3-5418-418d-b841-1479537b6c5d	5.6	1	2026-11-28 20:10:34.251916+00
9019a703-a380-4ace-945e-a7ea42e01e88	b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	e0e55403-b6e3-40c1-812f-4a718a1fb1e5	3.6	1	2026-11-28 20:10:34.251916+00
63ae7a08-f84b-40c5-bba7-74861b1153c9	b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	ea6635ab-ba2d-4790-a141-dbeb7d998da4	3.7	1	2026-11-28 20:10:34.251916+00
22553daf-1c23-44b4-9910-9dc1dcd4e2fc	b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	2b6d217d-a4e9-40f1-880b-8f5b1731c5dd	3.6	1	2026-11-28 20:10:34.251916+00
e8cc213f-a4bd-46ed-88a5-7741a345e6ea	b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	cb488de1-8149-46ab-9a2f-98ca275d48de	3.6	1	2026-11-28 20:10:34.251916+00
dd9b39f1-ec8f-443a-808d-c01e62a16b91	b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	2918f640-3f5b-48b0-b8ce-14a2377516fc	3.7	1	2026-11-28 20:10:34.251916+00
2c0defad-eda4-42df-8c64-609d9306abbf	b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	e7ba3aaf-de89-4fc3-9cb7-7af252e3153a	4.2	1	2026-11-28 20:10:34.251916+00
647a91a9-ed31-49d0-a734-0e000ff823e9	b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	813a99e0-a6b8-41ba-9b4f-599009171fce	4.4	1	2026-11-28 20:10:34.251916+00
cbf9283c-4e1b-47ec-bb23-30ce73e39684	b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	42a93698-62b9-4318-b4bd-9a13c25ad937	4.6	1	2026-11-28 20:10:34.251916+00
32cae937-48a6-4dd2-b747-b89dd9b33305	b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	0b65b4a6-3a25-4e37-be8e-d851d95dfc55	4.7	1	2026-11-28 20:10:34.251916+00
1693a249-cab6-443a-8e14-7ed9451249dd	b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	e840f564-a629-4eab-870e-c117eb9f54e2	4.7	1	2026-11-28 20:10:34.251916+00
233833fc-93c5-4eaf-aec5-6a7c2863beee	b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	aedc7878-f64d-4bac-94ce-1d67d199474b	4.8	1	2026-11-28 20:10:34.251916+00
4a4c8664-4d27-46c7-8cd1-66f2c9decaf6	b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	964ff029-3dfd-49b1-9ee5-9d1e1e7e55ad	4.9	1	2026-11-28 20:10:34.251916+00
777d5fe6-fb4f-49b7-8b36-577f340bab48	b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	e58d0bcf-8c01-409c-9782-0f3284bc83f3	5.2	1	2026-11-28 20:10:34.251916+00
bee47d4f-b0ef-4355-af61-6b678fe6ca74	b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	8b98124d-6063-4eac-ba8f-d73010c0d85e	5.5	1	2026-11-28 20:10:34.251916+00
7388602c-e6fb-4520-8b67-c7da11a91593	b3e271ad-cc8e-46c5-b4a9-fb0413d6ed40	171418f3-5418-418d-b841-1479537b6c5d	5.6	1	2026-11-28 20:10:34.251916+00
e6fec05a-0452-4031-a2cb-f07482364033	62748826-5b5c-44d6-8918-ce6b10d3fed2	e0e55403-b6e3-40c1-812f-4a718a1fb1e5	3.6	1	2026-11-28 20:10:34.251916+00
ba158107-8a8f-497a-9918-8a5f5b1da79d	62748826-5b5c-44d6-8918-ce6b10d3fed2	2b6d217d-a4e9-40f1-880b-8f5b1731c5dd	3.6	1	2026-11-28 20:10:34.251916+00
ce02be40-16fe-4505-b0cf-11f03874f0ee	62748826-5b5c-44d6-8918-ce6b10d3fed2	cb488de1-8149-46ab-9a2f-98ca275d48de	3.6	1	2026-11-28 20:10:34.251916+00
9d096fd3-5f69-4595-9b95-1cbba3980657	62748826-5b5c-44d6-8918-ce6b10d3fed2	2918f640-3f5b-48b0-b8ce-14a2377516fc	3.7	1	2026-11-28 20:10:34.251916+00
a3c2946a-7a91-420c-aadf-6809ac48b36a	62748826-5b5c-44d6-8918-ce6b10d3fed2	e7ba3aaf-de89-4fc3-9cb7-7af252e3153a	4.2	1	2026-11-28 20:10:34.251916+00
85b1c934-ea2d-4ad9-9943-fceeab32c5bc	62748826-5b5c-44d6-8918-ce6b10d3fed2	813a99e0-a6b8-41ba-9b4f-599009171fce	4.4	1	2026-11-28 20:10:34.251916+00
9c2da410-b796-4a3e-98fa-4778b0c33e6f	62748826-5b5c-44d6-8918-ce6b10d3fed2	42a93698-62b9-4318-b4bd-9a13c25ad937	4.6	1	2026-11-28 20:10:34.251916+00
3bdcc926-a50f-407e-bfc1-7149e6f2b320	62748826-5b5c-44d6-8918-ce6b10d3fed2	0b65b4a6-3a25-4e37-be8e-d851d95dfc55	4.7	1	2026-11-28 20:10:34.251916+00
64352dd8-1a7c-40be-92fc-94262a80d98b	62748826-5b5c-44d6-8918-ce6b10d3fed2	e840f564-a629-4eab-870e-c117eb9f54e2	4.7	1	2026-11-28 20:10:34.251916+00
a98aeb8d-f0ce-4ceb-962a-89ffb3cff2e7	62748826-5b5c-44d6-8918-ce6b10d3fed2	aedc7878-f64d-4bac-94ce-1d67d199474b	4.8	1	2026-11-28 20:10:34.251916+00
938aade5-5742-4361-8221-e455c2b1b083	62748826-5b5c-44d6-8918-ce6b10d3fed2	e58d0bcf-8c01-409c-9782-0f3284bc83f3	5.2	1	2026-11-28 20:10:34.251916+00
6aaf336e-c2ea-4bc7-ac45-4563b17ad384	62748826-5b5c-44d6-8918-ce6b10d3fed2	8b98124d-6063-4eac-ba8f-d73010c0d85e	5.5	1	2026-11-28 20:10:34.251916+00
9dc056fc-1fc5-4210-bccb-9548ea48d894	62748826-5b5c-44d6-8918-ce6b10d3fed2	171418f3-5418-418d-b841-1479537b6c5d	5.6	1	2026-11-28 20:10:34.251916+00
d9dc289c-acbd-4969-a168-3eb1c32867d9	62748826-5b5c-44d6-8918-ce6b10d3fed2	24367909-27b4-4bf6-be99-8ba3c8e648e7	6.9	2	2026-11-29 22:26:31.714715+00
\.


--
-- Data for Name: transfers; Type: TABLE DATA; Schema: app; Owner: -
--

COPY app.transfers (id, entry_id, gameweek_id, player_in, player_out, points_hit, created_at, batch_id, sell_price, buy_price, hit, reversed_by, seq) FROM stdin;
e0b39ff8-b5b9-4cf2-8b4a-ccae6f67de8e	3b2e0224-71a8-421a-9888-21651edb52b8	0ca678f2-2748-473c-8463-6868b2524c9f	98add4e9-3998-44e1-b099-b773f1a7e0ae	171418f3-5418-418d-b841-1479537b6c5d	0	2026-11-28 20:10:34.251916+00	\N	\N	\N	0	\N	1
74430e73-cd5a-474b-b093-7d662733fc70	12aba60f-cfd0-496e-9899-dce443474ffa	0ca678f2-2748-473c-8463-6868b2524c9f	98add4e9-3998-44e1-b099-b773f1a7e0ae	171418f3-5418-418d-b841-1479537b6c5d	0	2026-11-28 20:10:34.251916+00	\N	\N	\N	0	\N	2
0fb395ca-26cc-4e17-85e2-798cadc1ac96	12aba60f-cfd0-496e-9899-dce443474ffa	0ca678f2-2748-473c-8463-6868b2524c9f	add6d720-26fa-4f0c-a629-eb8b1293ac29	8b98124d-6063-4eac-ba8f-d73010c0d85e	2	2026-11-28 20:10:34.251916+00	\N	\N	\N	0	\N	3
91c3632c-6fc4-4378-b067-ca9e42413b18	62748826-5b5c-44d6-8918-ce6b10d3fed2	0ca678f2-2748-473c-8463-6868b2524c9f	f6b5dbf6-406e-49d2-935f-adca36c7d0c0	964ff029-3dfd-49b1-9ee5-9d1e1e7e55ad	0	2026-11-29 21:39:24.652524+00	\N	4.9	6.8	0	\N	13
82195a18-438b-4c61-8c51-de0858ebc8dc	62748826-5b5c-44d6-8918-ce6b10d3fed2	0ca678f2-2748-473c-8463-6868b2524c9f	31f2dbda-6446-476a-8b87-f04653ffcaeb	ea6635ab-ba2d-4790-a141-dbeb7d998da4	4	2026-11-29 22:07:20.910772+00	d9fe3343-e8f9-4fc6-8dcc-3bdaefc8b2dc	3.7	4.3	0	\N	14
dc68f015-4fd3-4770-ba06-2986a5b7c14d	62748826-5b5c-44d6-8918-ce6b10d3fed2	0ca678f2-2748-473c-8463-6868b2524c9f	24367909-27b4-4bf6-be99-8ba3c8e648e7	f6b5dbf6-406e-49d2-935f-adca36c7d0c0	4	2026-11-29 22:26:31.714715+00	c30e7563-c0c6-4f3f-9151-e04a6c8e38c6	6.8	6.9	0	\N	15
\.


--
-- Name: transfers_seq_seq; Type: SEQUENCE SET; Schema: app; Owner: -
--

SELECT pg_catalog.setval('app.transfers_seq_seq', 27, true);


--
-- Name: device_tokens device_tokens_pkey; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.device_tokens
    ADD CONSTRAINT device_tokens_pkey PRIMARY KEY (id);


--
-- Name: device_tokens device_tokens_token_key; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.device_tokens
    ADD CONSTRAINT device_tokens_token_key UNIQUE (token);


--
-- Name: entries entries_pkey; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.entries
    ADD CONSTRAINT entries_pkey PRIMARY KEY (id);


--
-- Name: entries entries_user_id_key; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.entries
    ADD CONSTRAINT entries_user_id_key UNIQUE (user_id);


--
-- Name: entry_gameweek_results entry_gameweek_results_pkey; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.entry_gameweek_results
    ADD CONSTRAINT entry_gameweek_results_pkey PRIMARY KEY (entry_id, gameweek_id);


--
-- Name: fixtures fixtures_pkey; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.fixtures
    ADD CONSTRAINT fixtures_pkey PRIMARY KEY (id);


--
-- Name: gameweeks gameweeks_number_key; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.gameweeks
    ADD CONSTRAINT gameweeks_number_key UNIQUE (number);


--
-- Name: gameweeks gameweeks_pkey; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.gameweeks
    ADD CONSTRAINT gameweeks_pkey PRIMARY KEY (id);


--
-- Name: lineup_players lineup_players_pkey; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.lineup_players
    ADD CONSTRAINT lineup_players_pkey PRIMARY KEY (lineup_id, player_id);


--
-- Name: lineups lineups_entry_id_gameweek_id_key; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.lineups
    ADD CONSTRAINT lineups_entry_id_gameweek_id_key UNIQUE (entry_id, gameweek_id);


--
-- Name: lineups lineups_pkey; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.lineups
    ADD CONSTRAINT lineups_pkey PRIMARY KEY (id);


--
-- Name: player_gameweek_stats player_gameweek_stats_fixture_id_player_id_key; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.player_gameweek_stats
    ADD CONSTRAINT player_gameweek_stats_fixture_id_player_id_key UNIQUE (fixture_id, player_id);


--
-- Name: player_gameweek_stats player_gameweek_stats_pkey; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.player_gameweek_stats
    ADD CONSTRAINT player_gameweek_stats_pkey PRIMARY KEY (id);


--
-- Name: players players_pkey; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.players
    ADD CONSTRAINT players_pkey PRIMARY KEY (id);


--
-- Name: profiles profiles_pkey; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.profiles
    ADD CONSTRAINT profiles_pkey PRIMARY KEY (id);


--
-- Name: profiles profiles_username_key; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.profiles
    ADD CONSTRAINT profiles_username_key UNIQUE (username);


--
-- Name: real_teams real_teams_name_key; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.real_teams
    ADD CONSTRAINT real_teams_name_key UNIQUE (name);


--
-- Name: real_teams real_teams_pkey; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.real_teams
    ADD CONSTRAINT real_teams_pkey PRIMARY KEY (id);


--
-- Name: real_teams real_teams_short_code_key; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.real_teams
    ADD CONSTRAINT real_teams_short_code_key UNIQUE (short_code);


--
-- Name: scoring_rules scoring_rules_pkey; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.scoring_rules
    ADD CONSTRAINT scoring_rules_pkey PRIMARY KEY (key);


--
-- Name: settings settings_pkey; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.settings
    ADD CONSTRAINT settings_pkey PRIMARY KEY (key);


--
-- Name: squad_players squad_players_entry_id_player_id_key; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.squad_players
    ADD CONSTRAINT squad_players_entry_id_player_id_key UNIQUE (entry_id, player_id);


--
-- Name: squad_players squad_players_pkey; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.squad_players
    ADD CONSTRAINT squad_players_pkey PRIMARY KEY (id);


--
-- Name: transfers transfers_pkey; Type: CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.transfers
    ADD CONSTRAINT transfers_pkey PRIMARY KEY (id);


--
-- Name: device_tokens_user_idx; Type: INDEX; Schema: app; Owner: -
--

CREATE INDEX device_tokens_user_idx ON app.device_tokens USING btree (user_id);


--
-- Name: egw_total_idx; Type: INDEX; Schema: app; Owner: -
--

CREATE INDEX egw_total_idx ON app.entry_gameweek_results USING btree (total_points DESC);


--
-- Name: fixtures_gw_idx; Type: INDEX; Schema: app; Owner: -
--

CREATE INDEX fixtures_gw_idx ON app.fixtures USING btree (gameweek_id);


--
-- Name: fixtures_status_idx; Type: INDEX; Schema: app; Owner: -
--

CREATE INDEX fixtures_status_idx ON app.fixtures USING btree (status);


--
-- Name: players_position_idx; Type: INDEX; Schema: app; Owner: -
--

CREATE INDEX players_position_idx ON app.players USING btree ("position");


--
-- Name: players_status_idx; Type: INDEX; Schema: app; Owner: -
--

CREATE INDEX players_status_idx ON app.players USING btree (status);


--
-- Name: players_team_idx; Type: INDEX; Schema: app; Owner: -
--

CREATE INDEX players_team_idx ON app.players USING btree (team_id);


--
-- Name: squad_players_entry_idx; Type: INDEX; Schema: app; Owner: -
--

CREATE INDEX squad_players_entry_idx ON app.squad_players USING btree (entry_id);


--
-- Name: stats_fixture_idx; Type: INDEX; Schema: app; Owner: -
--

CREATE INDEX stats_fixture_idx ON app.player_gameweek_stats USING btree (fixture_id);


--
-- Name: transfers_batch_idx; Type: INDEX; Schema: app; Owner: -
--

CREATE INDEX transfers_batch_idx ON app.transfers USING btree (batch_id);


--
-- Name: transfers_entry_idx; Type: INDEX; Schema: app; Owner: -
--

CREATE INDEX transfers_entry_idx ON app.transfers USING btree (entry_id);


--
-- Name: transfers_gw_entry_idx; Type: INDEX; Schema: app; Owner: -
--

CREATE INDEX transfers_gw_entry_idx ON app.transfers USING btree (entry_id, gameweek_id);


--
-- Name: profiles profiles_touch; Type: TRIGGER; Schema: app; Owner: -
--

CREATE TRIGGER profiles_touch BEFORE UPDATE ON app.profiles FOR EACH ROW EXECUTE FUNCTION app.touch_updated_at();


--
-- Name: device_tokens device_tokens_user_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.device_tokens
    ADD CONSTRAINT device_tokens_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: entries entries_user_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.entries
    ADD CONSTRAINT entries_user_id_fkey FOREIGN KEY (user_id) REFERENCES app.profiles(id) ON DELETE CASCADE;


--
-- Name: entry_gameweek_results entry_gameweek_results_captain_player_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.entry_gameweek_results
    ADD CONSTRAINT entry_gameweek_results_captain_player_id_fkey FOREIGN KEY (captain_player_id) REFERENCES app.players(id);


--
-- Name: entry_gameweek_results entry_gameweek_results_entry_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.entry_gameweek_results
    ADD CONSTRAINT entry_gameweek_results_entry_id_fkey FOREIGN KEY (entry_id) REFERENCES app.entries(id) ON DELETE CASCADE;


--
-- Name: entry_gameweek_results entry_gameweek_results_gameweek_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.entry_gameweek_results
    ADD CONSTRAINT entry_gameweek_results_gameweek_id_fkey FOREIGN KEY (gameweek_id) REFERENCES app.gameweeks(id) ON DELETE CASCADE;


--
-- Name: fixtures fixtures_away_team_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.fixtures
    ADD CONSTRAINT fixtures_away_team_id_fkey FOREIGN KEY (away_team_id) REFERENCES app.real_teams(id);


--
-- Name: fixtures fixtures_gameweek_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.fixtures
    ADD CONSTRAINT fixtures_gameweek_id_fkey FOREIGN KEY (gameweek_id) REFERENCES app.gameweeks(id) ON DELETE CASCADE;


--
-- Name: fixtures fixtures_home_team_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.fixtures
    ADD CONSTRAINT fixtures_home_team_id_fkey FOREIGN KEY (home_team_id) REFERENCES app.real_teams(id);


--
-- Name: lineup_players lineup_players_lineup_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.lineup_players
    ADD CONSTRAINT lineup_players_lineup_id_fkey FOREIGN KEY (lineup_id) REFERENCES app.lineups(id) ON DELETE CASCADE;


--
-- Name: lineup_players lineup_players_player_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.lineup_players
    ADD CONSTRAINT lineup_players_player_id_fkey FOREIGN KEY (player_id) REFERENCES app.players(id);


--
-- Name: lineups lineups_captain_player_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.lineups
    ADD CONSTRAINT lineups_captain_player_id_fkey FOREIGN KEY (captain_player_id) REFERENCES app.players(id);


--
-- Name: lineups lineups_entry_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.lineups
    ADD CONSTRAINT lineups_entry_id_fkey FOREIGN KEY (entry_id) REFERENCES app.entries(id) ON DELETE CASCADE;


--
-- Name: lineups lineups_gameweek_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.lineups
    ADD CONSTRAINT lineups_gameweek_id_fkey FOREIGN KEY (gameweek_id) REFERENCES app.gameweeks(id) ON DELETE CASCADE;


--
-- Name: lineups lineups_vice_player_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.lineups
    ADD CONSTRAINT lineups_vice_player_id_fkey FOREIGN KEY (vice_player_id) REFERENCES app.players(id);


--
-- Name: player_gameweek_stats player_gameweek_stats_fixture_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.player_gameweek_stats
    ADD CONSTRAINT player_gameweek_stats_fixture_id_fkey FOREIGN KEY (fixture_id) REFERENCES app.fixtures(id) ON DELETE CASCADE;


--
-- Name: player_gameweek_stats player_gameweek_stats_player_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.player_gameweek_stats
    ADD CONSTRAINT player_gameweek_stats_player_id_fkey FOREIGN KEY (player_id) REFERENCES app.players(id) ON DELETE CASCADE;


--
-- Name: players players_team_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.players
    ADD CONSTRAINT players_team_id_fkey FOREIGN KEY (team_id) REFERENCES app.real_teams(id) ON DELETE CASCADE;


--
-- Name: profiles profiles_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.profiles
    ADD CONSTRAINT profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: squad_players squad_players_entry_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.squad_players
    ADD CONSTRAINT squad_players_entry_id_fkey FOREIGN KEY (entry_id) REFERENCES app.entries(id) ON DELETE CASCADE;


--
-- Name: squad_players squad_players_player_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.squad_players
    ADD CONSTRAINT squad_players_player_id_fkey FOREIGN KEY (player_id) REFERENCES app.players(id);


--
-- Name: transfers transfers_entry_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.transfers
    ADD CONSTRAINT transfers_entry_id_fkey FOREIGN KEY (entry_id) REFERENCES app.entries(id) ON DELETE CASCADE;


--
-- Name: transfers transfers_gameweek_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.transfers
    ADD CONSTRAINT transfers_gameweek_id_fkey FOREIGN KEY (gameweek_id) REFERENCES app.gameweeks(id);


--
-- Name: transfers transfers_player_in_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.transfers
    ADD CONSTRAINT transfers_player_in_fkey FOREIGN KEY (player_in) REFERENCES app.players(id);


--
-- Name: transfers transfers_player_out_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.transfers
    ADD CONSTRAINT transfers_player_out_fkey FOREIGN KEY (player_out) REFERENCES app.players(id);


--
-- Name: transfers transfers_reversed_by_fkey; Type: FK CONSTRAINT; Schema: app; Owner: -
--

ALTER TABLE ONLY app.transfers
    ADD CONSTRAINT transfers_reversed_by_fkey FOREIGN KEY (reversed_by) REFERENCES app.transfers(id);


--
-- Name: device_tokens; Type: ROW SECURITY; Schema: app; Owner: -
--

ALTER TABLE app.device_tokens ENABLE ROW LEVEL SECURITY;

--
-- Name: device_tokens device_tokens_own; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY device_tokens_own ON app.device_tokens TO authenticated USING ((user_id = auth.uid())) WITH CHECK ((user_id = auth.uid()));


--
-- Name: entry_gameweek_results egw_results_read; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY egw_results_read ON app.entry_gameweek_results FOR SELECT TO authenticated USING (true);


--
-- Name: entries; Type: ROW SECURITY; Schema: app; Owner: -
--

ALTER TABLE app.entries ENABLE ROW LEVEL SECURITY;

--
-- Name: entries entries_owner; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY entries_owner ON app.entries TO authenticated USING ((user_id = auth.uid())) WITH CHECK ((user_id = auth.uid()));


--
-- Name: entry_gameweek_results; Type: ROW SECURITY; Schema: app; Owner: -
--

ALTER TABLE app.entry_gameweek_results ENABLE ROW LEVEL SECURITY;

--
-- Name: fixtures; Type: ROW SECURITY; Schema: app; Owner: -
--

ALTER TABLE app.fixtures ENABLE ROW LEVEL SECURITY;

--
-- Name: fixtures fixtures_admin_write; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY fixtures_admin_write ON app.fixtures TO authenticated USING (app.is_admin()) WITH CHECK (app.is_admin());


--
-- Name: fixtures fixtures_read; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY fixtures_read ON app.fixtures FOR SELECT TO authenticated USING (true);


--
-- Name: gameweeks; Type: ROW SECURITY; Schema: app; Owner: -
--

ALTER TABLE app.gameweeks ENABLE ROW LEVEL SECURITY;

--
-- Name: gameweeks gameweeks_admin_write; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY gameweeks_admin_write ON app.gameweeks TO authenticated USING (app.is_admin()) WITH CHECK (app.is_admin());


--
-- Name: gameweeks gameweeks_read; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY gameweeks_read ON app.gameweeks FOR SELECT TO authenticated USING (true);


--
-- Name: lineup_players; Type: ROW SECURITY; Schema: app; Owner: -
--

ALTER TABLE app.lineup_players ENABLE ROW LEVEL SECURITY;

--
-- Name: lineup_players lineup_players_owner; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY lineup_players_owner ON app.lineup_players TO authenticated USING ((lineup_id IN ( SELECT l.id
   FROM (app.lineups l
     JOIN app.entries e ON ((e.id = l.entry_id)))
  WHERE (e.user_id = auth.uid())))) WITH CHECK ((lineup_id IN ( SELECT l.id
   FROM (app.lineups l
     JOIN app.entries e ON ((e.id = l.entry_id)))
  WHERE (e.user_id = auth.uid()))));


--
-- Name: lineups; Type: ROW SECURITY; Schema: app; Owner: -
--

ALTER TABLE app.lineups ENABLE ROW LEVEL SECURITY;

--
-- Name: lineups lineups_owner; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY lineups_owner ON app.lineups TO authenticated USING ((entry_id IN ( SELECT entries.id
   FROM app.entries
  WHERE (entries.user_id = auth.uid())))) WITH CHECK ((entry_id IN ( SELECT entries.id
   FROM app.entries
  WHERE (entries.user_id = auth.uid()))));


--
-- Name: player_gameweek_stats; Type: ROW SECURITY; Schema: app; Owner: -
--

ALTER TABLE app.player_gameweek_stats ENABLE ROW LEVEL SECURITY;

--
-- Name: players; Type: ROW SECURITY; Schema: app; Owner: -
--

ALTER TABLE app.players ENABLE ROW LEVEL SECURITY;

--
-- Name: players players_admin_write; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY players_admin_write ON app.players TO authenticated USING (app.is_admin()) WITH CHECK (app.is_admin());


--
-- Name: players players_read; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY players_read ON app.players FOR SELECT TO authenticated USING (true);


--
-- Name: profiles; Type: ROW SECURITY; Schema: app; Owner: -
--

ALTER TABLE app.profiles ENABLE ROW LEVEL SECURITY;

--
-- Name: profiles profiles_read; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY profiles_read ON app.profiles FOR SELECT TO authenticated USING (true);


--
-- Name: profiles profiles_update_own; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY profiles_update_own ON app.profiles FOR UPDATE TO authenticated USING ((id = auth.uid())) WITH CHECK ((id = auth.uid()));


--
-- Name: real_teams; Type: ROW SECURITY; Schema: app; Owner: -
--

ALTER TABLE app.real_teams ENABLE ROW LEVEL SECURITY;

--
-- Name: real_teams real_teams_read; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY real_teams_read ON app.real_teams FOR SELECT TO authenticated USING (true);


--
-- Name: scoring_rules; Type: ROW SECURITY; Schema: app; Owner: -
--

ALTER TABLE app.scoring_rules ENABLE ROW LEVEL SECURITY;

--
-- Name: scoring_rules scoring_rules_read; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY scoring_rules_read ON app.scoring_rules FOR SELECT TO authenticated USING (true);


--
-- Name: settings; Type: ROW SECURITY; Schema: app; Owner: -
--

ALTER TABLE app.settings ENABLE ROW LEVEL SECURITY;

--
-- Name: settings settings_read; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY settings_read ON app.settings FOR SELECT TO authenticated USING (true);


--
-- Name: squad_players squad_owner; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY squad_owner ON app.squad_players TO authenticated USING ((entry_id IN ( SELECT entries.id
   FROM app.entries
  WHERE (entries.user_id = auth.uid())))) WITH CHECK ((entry_id IN ( SELECT entries.id
   FROM app.entries
  WHERE (entries.user_id = auth.uid()))));


--
-- Name: squad_players; Type: ROW SECURITY; Schema: app; Owner: -
--

ALTER TABLE app.squad_players ENABLE ROW LEVEL SECURITY;

--
-- Name: player_gameweek_stats stats_admin_write; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY stats_admin_write ON app.player_gameweek_stats TO authenticated USING (app.is_admin()) WITH CHECK (app.is_admin());


--
-- Name: player_gameweek_stats stats_read; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY stats_read ON app.player_gameweek_stats FOR SELECT TO authenticated USING (true);


--
-- Name: real_teams teams_admin_write; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY teams_admin_write ON app.real_teams TO authenticated USING (app.is_admin()) WITH CHECK (app.is_admin());


--
-- Name: transfers; Type: ROW SECURITY; Schema: app; Owner: -
--

ALTER TABLE app.transfers ENABLE ROW LEVEL SECURITY;

--
-- Name: transfers transfers_owner; Type: POLICY; Schema: app; Owner: -
--

CREATE POLICY transfers_owner ON app.transfers TO authenticated USING ((entry_id IN ( SELECT entries.id
   FROM app.entries
  WHERE (entries.user_id = auth.uid())))) WITH CHECK ((entry_id IN ( SELECT entries.id
   FROM app.entries
  WHERE (entries.user_id = auth.uid()))));


--
-- PostgreSQL database dump complete
--

\unrestrict cCQEmGv4OsKNQhm4MPkHxoz5s7DejAmA0x6y99cUqRK2QcBmbM6id1KjAql440R

