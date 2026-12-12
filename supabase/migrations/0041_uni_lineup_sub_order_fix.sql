-- =========================================================
-- 0041 — University app: lineup swap no longer collides on sub_order
-- =========================================================
-- Fixes "duplicate key value violates unique constraint uni_squad_sub_order"
-- raised when moving a player between starters and bench (starter <-> bench).
--
-- uni_set_lineup assigned each bench player sub_order 1..4 in a single UPDATE.
-- uni_squad_sub_order is a plain (non-deferrable) unique index, so the swap
-- transiently duplicated an existing sub_order while the UPDATE ran: the
-- incoming bench slot reused the outgoing bench player's sub_order before that
-- row had been moved to the starting XI (sub_order NULL). The slot index is
-- DEFERRABLE so it was never the problem.
--
-- Clear the squad's sub_order first in its own statement (NULL is excluded by
-- the partial index), then run the existing assignment UPDATE. No change to the
-- constraints themselves, mirroring the fix in 0040_uni_transfer_inplace.sql.

create or replace function public.uni_set_lineup(
  p_starters uuid[],
  p_bench uuid[]
) returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_squad uuid;
  v_count int;
begin
  perform public.uni_assert_editable();
  v_squad := public.uni_current_squad();
  if v_squad is null then raise exception 'no_squad'; end if;

  if p_starters is null or array_length(p_starters, 1) is distinct from 11 then
    raise exception 'starters_size';
  end if;
  if p_bench is null or array_length(p_bench, 1) is distinct from 4 then
    raise exception 'bench_size';
  end if;
  if p_starters && p_bench then
    raise exception 'player_in_both';
  end if;
  if (select count(distinct x) from unnest(p_starters) x) is distinct from 11
     or (select count(distinct x) from unnest(p_bench) x) is distinct from 4 then
    raise exception 'duplicate_player';
  end if;

  select count(*) into v_count
  from public.uni_squad_players
  where squad_id = v_squad and player_id = any(p_starters || p_bench);
  if v_count is distinct from 15 then
    raise exception 'invalid_player';
  end if;

  -- 1 GK · 3-5 DEF · 2-5 MID · 1-3 FWD (matches uni_autosub_legal)
  if (select count(*) from public.uni_players
      where id = any(p_starters) and position = 'GK') is distinct from 1 then
    raise exception 'invalid_formation';
  end if;
  if (select count(*) from public.uni_players
      where id = any(p_starters) and position = 'DEF') not between 3 and 5 then
    raise exception 'invalid_formation';
  end if;
  if (select count(*) from public.uni_players
      where id = any(p_starters) and position = 'MID') not between 2 and 5 then
    raise exception 'invalid_formation';
  end if;
  if (select count(*) from public.uni_players
      where id = any(p_starters) and position = 'FWD') not between 1 and 3 then
    raise exception 'invalid_formation';
  end if;

  -- Clear sub_order in its own statement so the reassignment below can reuse
  -- bench slots without a transient duplicate (see note at the top).
  update public.uni_squad_players
  set sub_order = null
  where squad_id = v_squad and sub_order is not null;

  update public.uni_squad_players sp
  set is_starter = s.is_starter,
      sub_order = s.sub_order,
      slot = s.slot
  from (
    select id, true as is_starter, null::int as sub_order, x.ord::int as slot
    from unnest(p_starters) with ordinality as x(id, ord)
    union all
    select id, false, b.ord::int, b.ord::int + 11
    from unnest(p_bench) with ordinality as b(id, ord)
  ) s
  where sp.squad_id = v_squad and sp.player_id = s.id;

  -- C/V must be on the pitch
  update public.uni_squad_players
  set is_captain = false
  where squad_id = v_squad and is_captain and not (player_id = any(p_starters));
  update public.uni_squad_players
  set is_vice = false
  where squad_id = v_squad and is_vice and not (player_id = any(p_starters));
end;
$$;

revoke all on function public.uni_set_lineup(uuid[], uuid[]) from public;
grant execute on function public.uni_set_lineup(uuid[], uuid[]) to authenticated;
