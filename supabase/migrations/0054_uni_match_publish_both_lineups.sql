-- =========================================================
-- 0054 — Match admin: publish needs both line-ups
-- =========================================================
-- `uni_match_admin_publish` only checked that *a* line-up existed, so a result
-- could be locked (and the fixture marked played) with one XI in place, paying
-- the starters of one club and nobody of the other. Publishing now requires a
-- starter from each of the two clubs.

create or replace function public.uni_match_admin_publish(p_fixture uuid)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_published boolean;
begin
  if not app.is_admin() then raise exception 'not_admin'; end if;

  select is_published into v_published from public.uni_match_state where fixture_id = p_fixture;
  if v_published is null then raise exception 'no_setup'; end if;
  if v_published then return; end if;

  -- Both XIs must be in before a result can be locked: publishing with one
  -- line-up would mark the fixture played and pay half the players.
  if (select count(distinct club_id)
      from public.uni_match_lineups
      where fixture_id = p_fixture and is_starter) < 2 then
    raise exception 'no_lineups';
  end if;

  update public.uni_match_state
  set phase = 'full',
      is_published = true,
      published_at = now(),
      updated_at = now()
  where fixture_id = p_fixture;

  perform public.uni_match_recalc(p_fixture);
end;
$$;
