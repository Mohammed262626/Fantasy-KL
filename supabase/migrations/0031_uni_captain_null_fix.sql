-- =========================================================
-- 0031 — Fix is_captain / is_vice null crash
-- =========================================================
-- `uni_set_captain` used `(player_id = p_captain)` directly. When the app
-- saved a lineup with no captain (or cleared the armband by dragging the
-- captain to the bench), `p_captain` was NULL, so the comparison produced
-- NULL for every row and violated the NOT NULL constraint:
--
--   null value in column "is_captain" of relation "uni_squad_players"
--   violates not-null constraint
--
-- Both flags are now always a real boolean. Sending NULL clears the flag.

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

  update public.uni_squad_players
  set is_captain = (p_captain is not null and player_id = p_captain),
      is_vice = (p_vice is not null and player_id = p_vice)
  where squad_id = v_squad;
end;
$$;

revoke all on function public.uni_set_captain(uuid, uuid) from public;
grant execute on function public.uni_set_captain(uuid, uuid) to authenticated;