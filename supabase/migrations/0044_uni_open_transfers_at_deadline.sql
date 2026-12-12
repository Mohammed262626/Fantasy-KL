-- =========================================================
-- 0044 — University app: open the next transfer window at the deadline
-- =========================================================
-- Until now `is_current` only advanced when an admin *finished* a gameweek:
-- uni_calculate_gameweek marked it finished, then pointed is_current at the
-- next one and granted the weekly free transfer. So once a deadline passed, the
-- gameweek stayed current with an expired deadline, uni_assert_editable raised
-- `deadline_passed`, and the next window stayed shut until the previous
-- gameweek had been scored — often hours later.
--
-- uni_advance_gameweeks() moves is_current to the gameweek that should be open
-- right now (the earliest not-finished one whose deadline has not passed yet)
-- and grants that gameweek's free transfer, independently of whether the
-- previous gameweek has finished. It is called by the app when it reads the
-- calendar, by every editable RPC (through uni_assert_editable) and by the
-- kamsa-deadline systemd timer, so the window opens as soon as the deadline
-- passes.

-- ---------------------------------------------------------------------------
-- advance the calendar to the open gameweek (idempotent)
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

revoke all on function public.uni_advance_gameweeks() from public;
grant execute on function public.uni_advance_gameweeks() to authenticated;

-- ---------------------------------------------------------------------------
-- any edit first opens the gameweek whose deadline has passed
-- ---------------------------------------------------------------------------
create or replace function public.uni_assert_editable()
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  -- Self-heal: open the gameweek whose deadline has passed even if nothing has
  -- advanced the calendar yet. No-op when the calendar is already correct.
  perform public.uni_advance_gameweeks();
  if exists (
    select 1 from public.uni_gameweeks
    where is_current
      and (transfers_locked or deadline <= now())
  ) then
    raise exception 'deadline_passed';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- scoring no longer owns the calendar or the free transfer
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
  v_replaced uuid[];
  v_used uuid[];
  v_target uuid;
  v_auto int;
  v_base int;
  v_extra int;
  v_cap_id uuid;
  v_hits int;
  b record;
begin
  if not app.is_admin() then
    raise exception 'not_admin';
  end if;

  select is_finished into v_finished
  from public.uni_gameweeks where id = p_gw;
  if not found then raise exception 'gw_not_found'; end if;
  -- Recalculation is allowed: results are upserted below. Only the first
  -- run closes the gameweek.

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

  -- 2. build each squad result (captain x2 + auto-subs + hits)
  for v_squad in select id from public.uni_squads loop
    v_replaced := '{}';
    v_used := '{}';
    v_auto := 0;

    for b in
      select sp.player_id, p.position, coalesce(st.minutes, 0) as minutes
      from public.uni_squad_players sp
      join public.uni_players p on p.id = sp.player_id
      left join public.uni_player_stats st
        on st.player_id = sp.player_id and st.gameweek_id = p_gw
      where sp.squad_id = v_squad and not sp.is_starter
      order by sp.sub_order nulls last
    loop
      if b.minutes <= 0 then continue; end if;
      if b.player_id = any(v_used) then continue; end if;

      select sp.player_id into v_target
      from public.uni_squad_players sp
      join public.uni_players p on p.id = sp.player_id
      left join public.uni_player_stats st
        on st.player_id = sp.player_id and st.gameweek_id = p_gw
      where sp.squad_id = v_squad
        and sp.is_starter
        and not (sp.player_id = any(v_replaced))
        and coalesce(st.minutes, 0) = 0
        and public.uni_autosub_legal(v_squad, sp.player_id, b.player_id, v_replaced)
      order by (p.position = b.position) desc, p.position, sp.player_id
      limit 1;

      if v_target is not null then
        v_replaced := array_append(v_replaced, v_target);
        v_used := array_append(v_used, b.player_id);
        v_auto := v_auto + 1;
      end if;
    end loop;

    -- points of the XI that actually played
    select coalesce(sum(st.points), 0) into v_base
    from public.uni_squad_players sp
    join public.uni_player_stats st
      on st.player_id = sp.player_id and st.gameweek_id = p_gw
    where sp.squad_id = v_squad
      and sp.is_starter
      and not (sp.player_id = any(v_replaced));
    v_base := v_base + coalesce((
      select sum(st.points) from public.uni_player_stats st
      where st.gameweek_id = p_gw and st.player_id = any(v_used)
    ), 0);

    -- captain, otherwise vice when the captain played 0 minutes
    select sp.player_id into v_cap_id
    from public.uni_squad_players sp
    join public.uni_player_stats st
      on st.player_id = sp.player_id and st.gameweek_id = p_gw
    where sp.squad_id = v_squad and sp.is_captain
      and st.minutes > 0
      and not (sp.player_id = any(v_replaced));
    if v_cap_id is null then
      select sp.player_id into v_cap_id
      from public.uni_squad_players sp
      join public.uni_player_stats st
        on st.player_id = sp.player_id and st.gameweek_id = p_gw
      where sp.squad_id = v_squad and sp.is_vice
        and st.minutes > 0
        and not (sp.player_id = any(v_replaced));
    end if;
    if v_cap_id is not null then
      select points into v_extra
      from public.uni_player_stats
      where gameweek_id = p_gw and player_id = v_cap_id;
      v_base := v_base + coalesce(v_extra, 0);
    end if;

    select coalesce(sum(points_hit), 0) into v_hits
    from public.uni_transfers
    where squad_id = v_squad and gameweek_id = p_gw;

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

revoke all on function public.uni_calculate_gameweek(uuid) from public;
grant execute on function public.uni_calculate_gameweek(uuid) to authenticated;
