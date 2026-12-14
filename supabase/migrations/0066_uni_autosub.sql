-- =========================================================
-- 0066 — University app: server-side auto-substitutions
-- =========================================================
-- Auto-subs already existed inside uni_score_squad, but:
--   * they ran as soon as any stat row existed, so a starter whose match had
--     not kicked off yet (0 minutes) could be replaced mid-gameweek;
--   * they were never stored, so the app could not show who came on;
--   * the Points screen never read them at all — it summed the starters
--     locally, so every bench point was lost.
--
-- This migration makes the substitution engine a single reusable function,
-- stores its output, and adds a read model for the Points screen.
--
--   uni_autosubs(p_gw,p_squad)     the (out,in) pairs, only once every fixture
--                                  in the gameweek has finished
--   uni_score_squad(...)           now built on uni_autosubs
--   uni_squad_subs                 stored pairs (written by the admin button)
--   uni_squad_gameweek(...)        effective lineup + arrows + total for the app

-- ---------------------------------------------------------------------------
-- stored substitutions (the frozen lineup is never touched)
-- ---------------------------------------------------------------------------
create table if not exists public.uni_squad_subs (
  gameweek_id   uuid not null references public.uni_gameweeks(id) on delete cascade,
  squad_id      uuid not null references public.uni_squads(id) on delete cascade,
  out_player_id uuid not null references public.uni_players(id),
  in_player_id  uuid not null references public.uni_players(id),
  sub_order     smallint,
  created_at    timestamptz not null default now(),
  -- a bench player comes on at most once, and a starter goes off at most once
  primary key (gameweek_id, squad_id, in_player_id),
  unique (gameweek_id, squad_id, out_player_id)
);

create index if not exists uni_squad_subs_squad_idx
  on public.uni_squad_subs (squad_id, gameweek_id);

alter table public.uni_squad_subs enable row level security;

-- Same visibility as the frozen lineup: public once the gameweek is locked,
-- private to its owner while the window is open.
drop policy if exists uni_squad_subs_read on public.uni_squad_subs;
create policy uni_squad_subs_read on public.uni_squad_subs
  for select to authenticated
  using (
    exists (
      select 1 from public.uni_gameweeks g
      where g.id = gameweek_id and g.deadline <= now()
    )
    or exists (
      select 1 from public.uni_squads s
      where s.id = squad_id and s.user_id = auth.uid()
    )
  );

grant select on public.uni_squad_subs to authenticated;

-- ---------------------------------------------------------------------------
-- the substitution engine
-- ---------------------------------------------------------------------------
-- Bench players are considered in sub_order. A bench player who played comes
-- on for the first legal starter who played 0 minutes and was not booked. A
-- goalkeeper is only ever replaced by the bench goalkeeper; every other sub
-- must leave a legal formation (3-5 DEF, 2-5 MID, 1-3 FWD). Each bench player
-- comes on at most once. Nothing is returned until every fixture in the
-- gameweek has finished (played / postponed / cancelled); a gameweek with no
-- fixtures counts as finished.
create or replace function public.uni_autosubs(p_gw uuid, p_squad uuid)
returns table (out_player_id uuid, in_player_id uuid, sub_order smallint)
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  v_replaced uuid[] := '{}';
  v_used uuid[] := '{}';
  v_target uuid;
  b record;
begin
  if exists (
    select 1 from public.uni_fixtures f
    where f.gameweek_id = p_gw
      and f.status not in ('played', 'postponed', 'cancelled')
  ) then
    return;
  end if;

  if not exists (
    select 1 from public.uni_squad_picks
    where gameweek_id = p_gw and squad_id = p_squad
  ) then
    return;
  end if;

  -- bench first, in sub_order
  for b in
    select pk.player_id, pk.sub_order, p.position,
           coalesce(st.minutes, 0) as minutes
    from public.uni_squad_picks pk
    join public.uni_players p on p.id = pk.player_id
    left join public.uni_player_stats st
      on st.player_id = pk.player_id and st.gameweek_id = p_gw
    where pk.gameweek_id = p_gw and pk.squad_id = p_squad and not pk.is_starter
    order by pk.sub_order nulls last, pk.player_id
  loop
    if b.minutes <= 0 then continue; end if;
    if b.player_id = any(v_used) then continue; end if;

    select pk.player_id into v_target
    from public.uni_squad_picks pk
    join public.uni_players p on p.id = pk.player_id
    left join public.uni_player_stats st
      on st.player_id = pk.player_id and st.gameweek_id = p_gw
    where pk.gameweek_id = p_gw
      and pk.squad_id = p_squad
      and pk.is_starter
      and not (pk.player_id = any(v_replaced))
      and coalesce(st.minutes, 0) = 0
      -- a starter who did not play but was booked is kept (no card = replace)
      and coalesce(st.yellow_cards, 0) = 0
      and coalesce(st.red_cards, 0) = 0
      and public.uni_autosub_legal_picks(
        p_gw, p_squad, pk.player_id, b.player_id, v_replaced)
    order by (p.position = b.position) desc, p.position, pk.player_id
    limit 1;

    if v_target is not null then
      v_replaced := array_append(v_replaced, v_target);
      v_used := array_append(v_used, b.player_id);
      out_player_id := v_target;
      in_player_id := b.player_id;
      sub_order := b.sub_order;
      return next;
    end if;
  end loop;
end;
$$;

revoke all on function public.uni_autosubs(uuid, uuid) from public;
grant execute on function public.uni_autosubs(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- one squad's score for one gameweek (same rules as before, now on the engine)
-- ---------------------------------------------------------------------------
create or replace function public.uni_score_squad(p_gw uuid, p_squad uuid)
returns table (base_points int, points_hit int, auto_subs int)
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  v_base int := 0;
  v_extra int;
  v_cap_id uuid;
  v_hits int;
  v_auto int := 0;
  v_out uuid[] := '{}';
  v_in uuid[] := '{}';
  r record;
begin
  if not exists (
    select 1 from public.uni_squad_picks
    where gameweek_id = p_gw and squad_id = p_squad
  ) then
    return;
  end if;

  for r in select * from public.uni_autosubs(p_gw, p_squad) loop
    v_out := array_append(v_out, r.out_player_id);
    v_in := array_append(v_in, r.in_player_id);
    v_auto := v_auto + 1;
  end loop;

  -- points of the XI that actually played (starters minus replaced, plus subs)
  select coalesce(sum(st.points), 0) into v_base
  from public.uni_squad_picks pk
  join public.uni_player_stats st
    on st.player_id = pk.player_id and st.gameweek_id = p_gw
  where pk.gameweek_id = p_gw
    and pk.squad_id = p_squad
    and pk.is_starter
    and not (pk.player_id = any(v_out));
  v_base := v_base + coalesce((
    select sum(st.points) from public.uni_player_stats st
    where st.gameweek_id = p_gw and st.player_id = any(v_in)
  ), 0);

  -- captain, otherwise vice when the captain played 0 minutes
  select pk.player_id into v_cap_id
  from public.uni_squad_picks pk
  join public.uni_player_stats st
    on st.player_id = pk.player_id and st.gameweek_id = p_gw
  where pk.gameweek_id = p_gw and pk.squad_id = p_squad and pk.is_captain
    and st.minutes > 0
    and not (pk.player_id = any(v_out));
  if v_cap_id is null then
    select pk.player_id into v_cap_id
    from public.uni_squad_picks pk
    join public.uni_player_stats st
      on st.player_id = pk.player_id and st.gameweek_id = p_gw
    where pk.gameweek_id = p_gw and pk.squad_id = p_squad and pk.is_vice
      and st.minutes > 0
      and not (pk.player_id = any(v_out));
  end if;
  if v_cap_id is not null then
    select points into v_extra
    from public.uni_player_stats
    where gameweek_id = p_gw and player_id = v_cap_id;
    v_base := v_base + coalesce(v_extra, 0);
  end if;

  select coalesce(sum(t.points_hit), 0) into v_hits
  from public.uni_transfers t
  where t.squad_id = p_squad and t.gameweek_id = p_gw;

  return query select v_base, v_hits, v_auto;
end;
$$;

revoke all on function public.uni_score_squad(uuid, uuid) from public;
grant execute on function public.uni_score_squad(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- the Points screen read model: the effective lineup, with arrows and total
-- ---------------------------------------------------------------------------
-- Returns one row per frozen pick (so the app can keep the pitch layout) with
-- the effective starter/captain flags after substitutions, in/out flags, and
-- the gameweek total on every row. `points` is the raw stat points; the app
-- doubles the effective captain. Returns no row while the gameweek has no
-- snapshot yet (open window).
create or replace function public.uni_squad_gameweek(p_squad uuid, p_gw uuid)
returns table (
  player_id uuid,
  player jsonb,
  is_starter boolean,
  is_captain boolean,
  is_vice boolean,
  was_starter boolean,
  sub_in boolean,
  sub_out boolean,
  slot smallint,
  sub_order smallint,
  minutes int,
  points int,
  base_points int,
  points_hit int,
  auto_subs int,
  subs_applied boolean
)
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  v_out uuid[] := '{}';
  v_in uuid[] := '{}';
  v_cap uuid;
  v_base int := 0;
  v_hits int := 0;
  v_auto int := 0;
  v_applied boolean;
  r record;
begin
  if not exists (
    select 1 from public.uni_squad_picks
    where gameweek_id = p_gw and squad_id = p_squad
  ) then
    return;
  end if;

  -- substitutions only apply once the gameweek is complete
  v_applied := not exists (
    select 1 from public.uni_fixtures f
    where f.gameweek_id = p_gw
      and f.status not in ('played', 'postponed', 'cancelled')
  );

  for r in select * from public.uni_autosubs(p_gw, p_squad) loop
    v_out := array_append(v_out, r.out_player_id);
    v_in := array_append(v_in, r.in_player_id);
  end loop;

  select f.base_points, f.points_hit, f.auto_subs
    into v_base, v_hits, v_auto
  from public.uni_score_squad(p_gw, p_squad) f;

  -- effective captain: the captain if he played, else the vice
  select pk.player_id into v_cap
  from public.uni_squad_picks pk
  join public.uni_player_stats st
    on st.player_id = pk.player_id and st.gameweek_id = p_gw
  where pk.gameweek_id = p_gw and pk.squad_id = p_squad and pk.is_captain
    and st.minutes > 0
    and not (pk.player_id = any(v_out));
  if v_cap is null then
    select pk.player_id into v_cap
    from public.uni_squad_picks pk
    join public.uni_player_stats st
      on st.player_id = pk.player_id and st.gameweek_id = p_gw
    where pk.gameweek_id = p_gw and pk.squad_id = p_squad and pk.is_vice
      and st.minutes > 0
      and not (pk.player_id = any(v_out));
  end if;

  return query
  select
    pk.player_id,
    to_jsonb(p) || jsonb_build_object('uni_clubs', to_jsonb(c)),
    (pk.is_starter and not (pk.player_id = any(v_out)))
      or (pk.player_id = any(v_in)),
    (pk.player_id = v_cap),
    pk.is_vice,
    pk.is_starter,
    (pk.player_id = any(v_in)),
    (pk.player_id = any(v_out)),
    pk.slot,
    pk.sub_order,
    coalesce(st.minutes, 0),
    coalesce(st.points, 0),
    coalesce(v_base, 0),
    coalesce(v_hits, 0),
    coalesce(v_auto, 0),
    v_applied
  from public.uni_squad_picks pk
  join public.uni_players p on p.id = pk.player_id
  join public.uni_clubs c on c.id = p.club_id
  left join public.uni_player_stats st
    on st.player_id = pk.player_id and st.gameweek_id = p_gw
  where pk.gameweek_id = p_gw and pk.squad_id = p_squad
  order by pk.is_starter desc, pk.slot nulls last, pk.sub_order nulls last,
           pk.player_id;
end;
$$;

revoke all on function public.uni_squad_gameweek(uuid, uuid) from public;
grant execute on function public.uni_squad_gameweek(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- the admin button also stores the substitutions (idempotent, corrects on rerun)
-- ---------------------------------------------------------------------------
create or replace function public.uni_calculate_gameweek(p_gw uuid)
returns int
language plpgsql
security definer
set search_path = app, public, auth
as $$
declare
  v_finished boolean;
  v_squad uuid;
  v_base int;
  v_hits int;
  v_auto int;
begin
  if not app.is_admin() then
    raise exception 'not_admin';
  end if;

  select is_finished into v_finished
  from public.uni_gameweeks where id = p_gw;
  if not found then raise exception 'gw_not_found'; end if;
  -- Recalculation is allowed: results are upserted below. Only the first
  -- run closes the gameweek.

  -- Make sure this gameweek's lineups are frozen (no-op once snapshotted).
  perform public.uni_snapshot_due_picks();

  -- 1. score every stat line (player points, no captain)
  update public.uni_player_stats st
  set points =
    case when st.minutes <= 0 then 0
         else case when st.minutes >= 60 then 2 else 1 end
    end
    + st.goals * (case p.position
        when 'GK' then 6 when 'DEF' then 6 when 'MID' then 5 else 4 end)
    + st.assists * 3
    + case when st.clean_sheet then
        case p.position when 'GK' then 4 when 'DEF' then 4 when 'MID' then 1 else 0 end
      else 0 end
    - st.yellow_cards
    - st.red_cards * 3
  from public.uni_players p
  where p.id = st.player_id and st.gameweek_id = p_gw;

  -- 2. build each squad result from the frozen lineup (captain x2, auto-subs,
  -- hits) and store the substitutions. Squads with no snapshot were not in it.
  for v_squad in select id from public.uni_squads loop
    select f.base_points, f.points_hit, f.auto_subs
      into v_base, v_hits, v_auto
    from public.uni_score_squad(p_gw, v_squad) f;
    if not found then continue; end if;

    insert into public.uni_squad_results
      (gameweek_id, squad_id, base_points, points_hit, total_points, auto_subs, calculated_at)
    values (p_gw, v_squad, v_base, v_hits, v_base - v_hits, v_auto, now())
    on conflict (gameweek_id, squad_id) do update
    set base_points = excluded.base_points,
        points_hit = excluded.points_hit,
        total_points = excluded.total_points,
        auto_subs = excluded.auto_subs,
        calculated_at = now();

    delete from public.uni_squad_subs
     where gameweek_id = p_gw and squad_id = v_squad;
    insert into public.uni_squad_subs
      (gameweek_id, squad_id, out_player_id, in_player_id, sub_order)
    select p_gw, v_squad, a.out_player_id, a.in_player_id, a.sub_order
    from public.uni_autosubs(p_gw, v_squad) a;
  end loop;

  -- 3. on the first run only: close this GW. is_current is (re)pointed at the
  -- gameweek that is actually open by uni_advance_gameweeks(), and the weekly
  -- free transfer is granted there — at the deadline, not here.
  if not v_finished then
    update public.uni_gameweeks
    set is_finished = true
    where id = p_gw;

    perform public.uni_advance_gameweeks();
  end if;

  return (select count(*) from public.uni_squad_results where gameweek_id = p_gw);
end;
$$;

revoke all on function public.uni_calculate_gameweek(uuid) from public;
grant execute on function public.uni_calculate_gameweek(uuid) to authenticated;
