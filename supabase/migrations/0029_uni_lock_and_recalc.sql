-- =========================================================
-- 0029 — University app: explicit transfer lock + idempotent scoring
-- =========================================================

alter table public.uni_gameweeks
  add column if not exists transfers_locked boolean not null default false;

create or replace function public.uni_assert_editable()
returns void
language plpgsql
stable
security definer
set search_path = public, auth
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if exists (
    select 1 from public.uni_gameweeks
    where is_current
      and (transfers_locked or deadline <= now())
  ) then
    raise exception 'deadline_passed';
  end if;
end;
$$;

create or replace function public.uni_calculate_gameweek(p_gw uuid)
returns int
language plpgsql
security definer
set search_path = app, public, auth
as $$
declare
  v_number int;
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
  v_next uuid;
  b record;
begin
  if not app.is_admin() then
    raise exception 'not_admin';
  end if;

  select number, is_finished into v_number, v_finished
  from public.uni_gameweeks where id = p_gw;
  if v_number is null then raise exception 'gw_not_found'; end if;
  -- Recalculation is allowed: results are upserted below. Only the first
  -- run closes the gameweek and grants the weekly free transfer.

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

  -- 3. on the first run only: close this GW, open the next one, grant the
  -- weekly free transfer. Re-runs leave the calendar and bank untouched.
  if not v_finished then
    update public.uni_gameweeks
    set is_finished = true, is_current = false
    where id = p_gw;

    select id into v_next
    from public.uni_gameweeks
    where number > v_number and not is_finished
    order by number
    limit 1;

    if v_next is not null then
      update public.uni_gameweeks set is_current = (id = v_next);
      update public.uni_squads set free_transfers = least(5, free_transfers + 1);
    end if;
  end if;

  return (select count(*) from public.uni_squad_results where gameweek_id = p_gw);
end;
$$;

revoke all on function public.uni_calculate_gameweek(uuid) from public;
grant execute on function public.uni_calculate_gameweek(uuid) to authenticated;
