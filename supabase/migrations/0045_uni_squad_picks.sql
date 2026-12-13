-- =========================================================
-- 0045 — University app: per-gameweek pick snapshots (FPL-style)
-- =========================================================
-- uni_squad_players holds ONE mutable squad per manager: a transfer/edit
-- rewrites the row in place (0040), and since 0044 the next window opens at the
-- deadline — so by the time a gameweek is scored or viewed, the lineup that
-- actually played it may already be gone. That makes it impossible to show a
-- rival's squad "for the previous gameweek", and it lets a late transfer leak
-- into an earlier gameweek's score.
--
-- FPL solves this by freezing each manager's picks per gameweek. We do the same:
-- uni_squad_picks is an immutable snapshot taken at the deadline (inside
-- uni_advance_gameweeks, before any transfer can mutate uni_squad_players).
-- Scoring and every read now go through the snapshot.
--
--   uni_squad_picks(p_gw)          freeze the lineup of one locked gameweek
--   uni_snapshot_due_picks()       freeze every gameweek whose deadline passed
--   uni_autosub_legal_picks(...)   formation guard over the snapshot
--   uni_score_squad(p_gw,p_squad)  one squad's base/hits/auto-subs from picks
--   uni_squad_weeks(p_squad)       every gameweek that squad has picks for + pts
--   uni_squad_lineup(p_squad,p_gw) the frozen lineup (with player details)

-- ---------------------------------------------------------------------------
-- the snapshot table
-- ---------------------------------------------------------------------------
create table if not exists public.uni_squad_picks (
  gameweek_id    uuid not null references public.uni_gameweeks(id) on delete cascade,
  squad_id       uuid not null references public.uni_squads(id) on delete cascade,
  player_id      uuid not null references public.uni_players(id),
  is_starter     boolean not null default false,
  is_captain     boolean not null default false,
  is_vice        boolean not null default false,
  slot           smallint,
  sub_order      smallint,
  purchase_price numeric(4,1) not null,
  created_at     timestamptz not null default now(),
  primary key (gameweek_id, squad_id, player_id)
);

create index if not exists uni_squad_picks_squad_idx
  on public.uni_squad_picks (squad_id, gameweek_id);

alter table public.uni_squad_picks enable row level security;

-- Locked gameweeks are public (anyone may browse a rival's past lineup, like
-- FPL); an open window stays private to its owner until its deadline passes.
drop policy if exists uni_squad_picks_read on public.uni_squad_picks;
create policy uni_squad_picks_read on public.uni_squad_picks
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

grant select on public.uni_squad_picks to authenticated;

-- ---------------------------------------------------------------------------
-- freeze one gameweek's lineups (idempotent: a frozen gameweek never changes)
-- ---------------------------------------------------------------------------
create or replace function public.uni_snapshot_picks(p_gw uuid)
returns int
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_count int;
begin
  -- Only a gameweek whose deadline has passed has a frozen lineup.
  if not exists (
    select 1 from public.uni_gameweeks where id = p_gw and deadline <= now()
  ) then
    return 0;
  end if;
  -- Immutable once written: re-runs (and the daily/deadline tick) are no-ops.
  if exists (
    select 1 from public.uni_squad_picks where gameweek_id = p_gw limit 1
  ) then
    return 0;
  end if;

  insert into public.uni_squad_picks
    (gameweek_id, squad_id, player_id, is_starter, is_captain, is_vice,
     slot, sub_order, purchase_price)
  select p_gw, sp.squad_id, sp.player_id, sp.is_starter, sp.is_captain,
         sp.is_vice, sp.slot, sp.sub_order, sp.purchase_price
  from public.uni_squad_players sp;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

revoke all on function public.uni_snapshot_picks(uuid) from public;
grant execute on function public.uni_snapshot_picks(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- freeze every gameweek that should have a snapshot but does not yet
-- ---------------------------------------------------------------------------
create or replace function public.uni_snapshot_due_picks()
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  g record;
  n int := 0;
begin
  for g in
    select id from public.uni_gameweeks
    where deadline <= now()
      and not exists (
        select 1 from public.uni_squad_picks pk where pk.gameweek_id = id
      )
  loop
    n := n + public.uni_snapshot_picks(g.id);
  end loop;
  return n;
end;
$$;

revoke all on function public.uni_snapshot_due_picks() from public;
grant execute on function public.uni_snapshot_due_picks() to authenticated;

-- ---------------------------------------------------------------------------
-- formation guard, identical to uni_autosub_legal but over the snapshot
-- ---------------------------------------------------------------------------
create or replace function public.uni_autosub_legal_picks(
  p_gw uuid,
  p_squad uuid,
  p_out uuid,
  p_in uuid,
  p_replaced uuid[]
) returns boolean
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  v_out text;
  v_in text;
  v_def int;
  v_mid int;
  v_fwd int;
begin
  select position into v_out from public.uni_players where id = p_out;
  select position into v_in from public.uni_players where id = p_in;
  if v_out is null or v_in is null then return false; end if;
  if v_out = 'GK' or v_in = 'GK' then
    return v_out = v_in;
  end if;

  select
    count(*) filter (where p.position = 'DEF'),
    count(*) filter (where p.position = 'MID'),
    count(*) filter (where p.position = 'FWD')
  into v_def, v_mid, v_fwd
  from public.uni_squad_picks pk
  join public.uni_players p on p.id = pk.player_id
  where pk.gameweek_id = p_gw
    and pk.squad_id = p_squad
    and pk.is_starter
    and not (pk.player_id = any(p_replaced))
    and pk.player_id <> p_out;

  v_def := v_def + case when v_in = 'DEF' then 1 else 0 end;
  v_mid := v_mid + case when v_in = 'MID' then 1 else 0 end;
  v_fwd := v_fwd + case when v_in = 'FWD' then 1 else 0 end;

  return v_def between 3 and 5
     and v_mid between 2 and 5
     and v_fwd between 1 and 3;
end;
$$;

revoke all on function public.uni_autosub_legal_picks(uuid, uuid, uuid, uuid, uuid[]) from public;
grant execute on function public.uni_autosub_legal_picks(uuid, uuid, uuid, uuid, uuid[]) to authenticated;

-- ---------------------------------------------------------------------------
-- one squad's score for one gameweek, computed from the frozen lineup
-- (same rules as uni_calculate_gameweek: captain x2, vice if the captain
--  blanked, auto-subs by sub_order, transfer hits). Returns no row when the
--  squad has no snapshot for that gameweek.
-- ---------------------------------------------------------------------------
create or replace function public.uni_score_squad(p_gw uuid, p_squad uuid)
returns table (base_points int, points_hit int, auto_subs int)
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  v_replaced uuid[] := '{}';
  v_used uuid[] := '{}';
  v_target uuid;
  v_auto int := 0;
  v_base int := 0;
  v_extra int;
  v_cap_id uuid;
  v_hits int;
  b record;
begin
  if not exists (
    select 1 from public.uni_squad_picks
    where gameweek_id = p_gw and squad_id = p_squad
  ) then
    return;
  end if;

  -- bench first, in sub_order
  for b in
    select pk.player_id, p.position, coalesce(st.minutes, 0) as minutes
    from public.uni_squad_picks pk
    join public.uni_players p on p.id = pk.player_id
    left join public.uni_player_stats st
      on st.player_id = pk.player_id and st.gameweek_id = p_gw
    where pk.gameweek_id = p_gw and pk.squad_id = p_squad and not pk.is_starter
    order by pk.sub_order nulls last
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
      and public.uni_autosub_legal_picks(
        p_gw, p_squad, pk.player_id, b.player_id, v_replaced)
    order by (p.position = b.position) desc, p.position, pk.player_id
    limit 1;

    if v_target is not null then
      v_replaced := array_append(v_replaced, v_target);
      v_used := array_append(v_used, b.player_id);
      v_auto := v_auto + 1;
    end if;
  end loop;

  -- points of the XI that actually played (starters minus replaced, plus subs)
  select coalesce(sum(st.points), 0) into v_base
  from public.uni_squad_picks pk
  join public.uni_player_stats st
    on st.player_id = pk.player_id and st.gameweek_id = p_gw
  where pk.gameweek_id = p_gw
    and pk.squad_id = p_squad
    and pk.is_starter
    and not (pk.player_id = any(v_replaced));
  v_base := v_base + coalesce((
    select sum(st.points) from public.uni_player_stats st
    where st.gameweek_id = p_gw and st.player_id = any(v_used)
  ), 0);

  -- captain, otherwise vice when the captain played 0 minutes
  select pk.player_id into v_cap_id
  from public.uni_squad_picks pk
  join public.uni_player_stats st
    on st.player_id = pk.player_id and st.gameweek_id = p_gw
  where pk.gameweek_id = p_gw and pk.squad_id = p_squad and pk.is_captain
    and st.minutes > 0
    and not (pk.player_id = any(v_replaced));
  if v_cap_id is null then
    select pk.player_id into v_cap_id
    from public.uni_squad_picks pk
    join public.uni_player_stats st
      on st.player_id = pk.player_id and st.gameweek_id = p_gw
    where pk.gameweek_id = p_gw and pk.squad_id = p_squad and pk.is_vice
      and st.minutes > 0
      and not (pk.player_id = any(v_replaced));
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
-- read models
-- ---------------------------------------------------------------------------

-- every gameweek this squad has a frozen lineup for, with its points
-- (stored once scored, live/provisional while the gameweek is being played).
create or replace function public.uni_squad_weeks(p_squad uuid)
returns table (
  gameweek_id uuid,
  number int,
  is_finished boolean,
  total_points int,
  is_final boolean
)
language sql
stable
security definer
set search_path = public, auth
as $$
  select
    g.id,
    g.number,
    g.is_finished,
    coalesce(r.total_points, s.base_points - s.points_hit, 0)::int as total_points,
    (r.gameweek_id is not null) as is_final
  from public.uni_gameweeks g
  join (
    select distinct gameweek_id
    from public.uni_squad_picks
    where squad_id = p_squad
  ) pk on pk.gameweek_id = g.id
  left join public.uni_squad_results r
    on r.gameweek_id = g.id and r.squad_id = p_squad
  left join lateral public.uni_score_squad(g.id, p_squad) s on true
  order by g.number;
$$;

-- the frozen lineup for one squad and gameweek (only once it has started)
create or replace function public.uni_squad_lineup(p_squad uuid, p_gw uuid)
returns table (
  player_id uuid,
  player_name text,
  player_position text,
  club_id uuid,
  price numeric,
  is_starter boolean,
  is_captain boolean,
  is_vice boolean,
  slot int,
  sub_order int,
  purchase_price numeric
)
language sql
stable
security definer
set search_path = public, auth
as $$
  select
    pk.player_id,
    p.name,
    p.position,
    p.club_id,
    p.price,
    pk.is_starter,
    pk.is_captain,
    pk.is_vice,
    pk.slot::int,
    pk.sub_order::int,
    pk.purchase_price
  from public.uni_squad_picks pk
  join public.uni_players p on p.id = pk.player_id
  where pk.squad_id = p_squad
    and pk.gameweek_id = p_gw
    and exists (
      select 1 from public.uni_gameweeks g
      where g.id = p_gw and g.deadline <= now()
    )
  order by pk.is_starter desc, pk.slot nulls last, pk.sub_order nulls last;
$$;

revoke all on function public.uni_squad_weeks(uuid) from public;
revoke all on function public.uni_squad_lineup(uuid, uuid) from public;
grant execute on function public.uni_squad_weeks(uuid) to authenticated;
grant execute on function public.uni_squad_lineup(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- open the window at the deadline: freeze lineups before anything can mutate
-- ---------------------------------------------------------------------------
create or replace function public.uni_advance_gameweeks()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old_number int;
  v_new_id uuid;
  v_new_number int;
begin
  -- Serialise concurrent callers (app refresh + timer + an edit) so the weekly
  -- free transfer is granted exactly once for a given transition.
  perform pg_advisory_xact_lock(hashtext('uni_advance_gameweeks'));

  -- Freeze the lineup of every gameweek whose deadline has passed *before* the
  -- window opens, so a later transfer cannot rewrite an earlier gameweek.
  perform public.uni_snapshot_due_picks();

  select number into v_old_number
  from public.uni_gameweeks
  where is_current
  limit 1;

  -- The gameweek being prepared: the earliest not-finished one whose deadline
  -- is still in the future.
  select id, number into v_new_id, v_new_number
  from public.uni_gameweeks
  where not is_finished and deadline > now()
  order by number
  limit 1;

  -- Once every remaining deadline has passed, stay on the latest not-finished
  -- gameweek instead of walking backwards.
  if v_new_id is null then
    select id, number into v_new_id, v_new_number
    from public.uni_gameweeks
    where not is_finished
    order by number desc
    limit 1;
  end if;

  -- Nothing is open any more: drop the flag from a finished current gameweek.
  if v_new_id is null then
    update public.uni_gameweeks set is_current = false where is_current;
    return;
  end if;

  update public.uni_gameweeks set is_current = (id = v_new_id);

  -- Grant the weekly free transfer only when we move *forward* into a new
  -- gameweek, so re-runs and the initial setup are no-ops.
  if v_old_number is not null and v_new_number > v_old_number then
    update public.uni_squads
    set free_transfers = least(5, free_transfers + 1);
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- scoring now reads the frozen lineup instead of the mutable squad row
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
  v_found boolean;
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
  -- hits). Squads with no snapshot for this gameweek were not in it.
  for v_squad in select id from public.uni_squads loop
    select f.base_points, f.points_hit, f.auto_subs
      into v_base, v_hits, v_auto, v_found
    from public.uni_score_squad(p_gw, v_squad) f;
    if not v_found then continue; end if;

    insert into public.uni_squad_results
      (gameweek_id, squad_id, base_points, points_hit, total_points, auto_subs, calculated_at)
    values (p_gw, v_squad, v_base, v_hits, v_base - v_hits, v_auto, now())
    on conflict (gameweek_id, squad_id) do update
    set base_points = excluded.base_points,
        points_hit = excluded.points_hit,
        total_points = excluded.total_points,
        auto_subs = excluded.auto_subs,
        calculated_at = now();
  end loop;

  -- 3. on the first run only: close this GW. is_current is (re)pointed at the
  -- gameweek that is actually open by uni_advance_gameweeks(), and the weekly
  -- free transfer is granted there — at the deadline, not here. Leaving
  -- is_current in place lets the advance see the transition if it had not run.
  if not v_finished then
    update public.uni_gameweeks
    set is_finished = true
    where id = p_gw;

    perform public.uni_advance_gameweeks();
  end if;

  return (select count(*) from public.uni_squad_results where gameweek_id = p_gw);
end;
$$;

revoke all on function public.uni_advance_gameweeks() from public;
revoke all on function public.uni_calculate_gameweek(uuid) from public;
grant execute on function public.uni_advance_gameweeks() to authenticated;
grant execute on function public.uni_calculate_gameweek(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- one-time backfill: every gameweek whose deadline has already passed gets its
-- lineup frozen now from the current rows. Idempotent, so the app/timer path
-- stays a no-op afterwards.
-- ---------------------------------------------------------------------------
select public.uni_snapshot_due_picks();
