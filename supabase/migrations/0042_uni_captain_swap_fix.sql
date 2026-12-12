-- =========================================================
-- 0042 — University app: armband swap no longer collides
-- =========================================================
-- Fixes "duplicate key value violates unique constraint uni_squad_one_captain"
-- (or uni_squad_one_vice) raised when the captain and vice-captain are changed
-- together — most reliably when they are swapped.
--
-- uni_set_captain wrote both flags in a single UPDATE. uni_squad_one_captain and
-- uni_squad_one_vice are partial unique indexes and are NOT deferrable, so
-- promoting a player to captain (is_captain true) while the outgoing captain's
-- row still carried is_captain true transiently duplicated the index. A swap is
-- guaranteed to collide in any row-update order.
--
-- Clearing both flags in their own statement first (is_captain/is_vice are NOT
-- NULL booleans) makes the following assignment collision-free, with no change
-- to the constraints themselves — mirroring 0040/0041.

create or replace function public.uni_set_captain(
  p_captain uuid,
  p_vice uuid
) returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_squad uuid;
begin
  perform public.uni_assert_editable();
  v_squad := public.uni_current_squad();
  if v_squad is null then raise exception 'no_squad'; end if;

  if p_captain is not null and p_captain = p_vice then
    raise exception 'same_player';
  end if;

  if p_captain is not null and not exists (
    select 1 from public.uni_squad_players
    where squad_id = v_squad and player_id = p_captain
      and is_starter
  ) then
    raise exception 'captain_not_starting';
  end if;
  if p_vice is not null and not exists (
    select 1 from public.uni_squad_players
    where squad_id = v_squad and player_id = p_vice
      and is_starter
  ) then
    raise exception 'vice_not_starting';
  end if;

  -- Clear both armbands first so the reassignment below never transiently
  -- duplicates the partial unique indexes (see note at the top).
  update public.uni_squad_players
  set is_captain = false,
      is_vice = false
  where squad_id = v_squad;

  update public.uni_squad_players
  set is_captain = (p_captain is not null and player_id = p_captain),
      is_vice = (p_vice is not null and player_id = p_vice)
  where squad_id = v_squad;
end;
$$;

revoke all on function public.uni_set_captain(uuid, uuid) from public;
grant execute on function public.uni_set_captain(uuid, uuid) to authenticated;
