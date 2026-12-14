-- ---------------------------------------------------------------------------
-- 0067: the formation guard must count the substitutes already brought on.
--
-- uni_autosub_legal_picks removed every replaced starter and the outgoing
-- starter but never added back the players who had already come off the bench,
-- so after one DEF->DEF substitution it saw one fewer DEF than the squad really
-- fielded and blocked the next legal substitution (e.g. a 4-3-3 that loses two
-- DEFs only gets one of them replaced). It now also counts p_used — the
-- incoming players — so the effective XI is judged correctly.
--
-- Server-only change: no app rebuild. It does change the score of any finished
-- gameweek where the under-count blocked a legal sub, so affected gameweeks
-- must be recalculated (uni_calculate_gameweek) after this is applied.
-- ---------------------------------------------------------------------------

-- The 5-arg form is replaced by a 6-arg form (p_used defaults to '{}', so the
-- old call shape keeps the old behaviour).
drop function if exists public.uni_autosub_legal_picks(uuid, uuid, uuid, uuid, uuid[]);

create or replace function public.uni_autosub_legal_picks(
  p_gw uuid,
  p_squad uuid,
  p_out uuid,
  p_in uuid,
  p_replaced uuid[],
  p_used uuid[] default '{}'
)
returns boolean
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

  -- the XI the substitution would produce: starters that are not already
  -- replaced and not the outgoing player, plus every substitute already on.
  select
    count(*) filter (where p.position = 'DEF'),
    count(*) filter (where p.position = 'MID'),
    count(*) filter (where p.position = 'FWD')
  into v_def, v_mid, v_fwd
  from (
    select pk.player_id
    from public.uni_squad_picks pk
    where pk.gameweek_id = p_gw
      and pk.squad_id = p_squad
      and pk.is_starter
      and not (pk.player_id = any(p_replaced))
      and pk.player_id <> p_out
    union all
    select unnest(p_used)
  ) u
  join public.uni_players p on p.id = u.player_id;

  v_def := v_def + case when v_in = 'DEF' then 1 else 0 end;
  v_mid := v_mid + case when v_in = 'MID' then 1 else 0 end;
  v_fwd := v_fwd + case when v_in = 'FWD' then 1 else 0 end;

  return v_def between 3 and 5
     and v_mid between 2 and 5
     and v_fwd between 1 and 3;
end;
$$;

revoke all on function public.uni_autosub_legal_picks(uuid, uuid, uuid, uuid, uuid[], uuid[]) from public;
grant execute on function public.uni_autosub_legal_picks(uuid, uuid, uuid, uuid, uuid[], uuid[]) to authenticated;

-- ---------------------------------------------------------------------------
-- the engine now hands the incoming players to the guard
-- ---------------------------------------------------------------------------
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
        p_gw, p_squad, pk.player_id, b.player_id, v_replaced, v_used)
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
