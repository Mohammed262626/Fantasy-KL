-- =========================================================
-- 0056 — University app: gameweek advance works through PostgREST again
-- =========================================================
-- Symptom: every editable action in the university app failed with
--   "UPDATE requires a WHERE clause"  (SQLSTATE 21000)
-- — changing the captain, saving a line-up, making transfers, and even the
-- admin "calculate gameweek" button. Reads were unaffected, so the app looked
-- alive while nothing could be written.
--
-- Cause: `uni_assert_editable()` (0044) calls `uni_advance_gameweeks()`, and
-- that function ran two unconditional UPDATEs with no WHERE clause:
--     update public.uni_gameweeks set is_current = (id = v_new_id);
--     update public.uni_squads    set free_transfers = least(5, free_transfers + 1);
-- PostgREST connects as the `authenticator` role, which preloads the
-- `safeupdate` library (see pg_roles.rolconfig: supautils, safeupdate). That
-- library rejects any UPDATE/DELETE without a WHERE clause, including one
-- inside a SECURITY DEFINER function, so the whole edit path raised before it
-- could do anything. The same statements ran fine from psql because the
-- superuser session does not load `safeupdate` — which is why this went
-- unnoticed until the live app was tested.
--
-- Fix: give both statements a real, idempotent WHERE clause. The final state is
-- identical to the previous unconditional write:
--   * gameweeks: touch only rows whose is_current already differs from the
--     target (is_current is NOT NULL, so `is distinct from` is exact);
--   * squads:    `least(5, free_transfers + 1)` only changes rows below the cap
--     (free_transfers is NOT NULL, CHECK 0..5).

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

  -- WHERE clause required: PostgREST runs this under the `safeupdate` library.
  update public.uni_gameweeks
  set is_current = (id = v_new_id)
  where is_current is distinct from (id = v_new_id);

  -- Grant the weekly free transfer only when we move *forward* into a new
  -- gameweek, so re-runs and the initial setup are no-ops.
  if v_old_number is not null and v_new_number > v_old_number then
    update public.uni_squads
    set free_transfers = least(5, free_transfers + 1)
    where free_transfers < 5;
  end if;
end;
$$;

revoke all on function public.uni_advance_gameweeks() from public;
grant execute on function public.uni_advance_gameweeks() to authenticated;
