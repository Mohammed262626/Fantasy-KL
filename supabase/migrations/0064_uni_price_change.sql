-- 0064 — price-change notifications + a bulk "raise every price" admin action.
--
-- An admin can raise every active player's price by a chosen 5–20%. The rise is
-- applied once, clamped to the existing 2.0–15.0 ceiling, and recorded in
-- `price_change` (which the pitch already renders). Every squad owner is then
-- told with a single `price_change` notification for that batch — the unique
-- (user_id, dedupe_key) index keeps the fan-out idempotent.
--
-- Depends on 0059 (notifications + per-type preferences).

-- ---------------------------------------------------------------------------
-- 1. a new notification kind
-- ---------------------------------------------------------------------------
alter table public.uni_notifications
  drop constraint if exists uni_notifications_kind_check;
alter table public.uni_notifications
  add constraint uni_notifications_kind_check
  check (kind in ('news', 'message', 'goal', 'red_card', 'result', 'price_change'));

-- ---------------------------------------------------------------------------
-- 2. a per-type switch for it
-- ---------------------------------------------------------------------------
alter table public.uni_notification_prefs
  add column if not exists price_change boolean not null default true;

-- Teach the preference setter about the new kind (same body as 0059, one extra
-- name in the whitelist).
create or replace function public.uni_set_notification_pref(
  p_kind    text,
  p_enabled boolean
) returns public.uni_notification_prefs
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_uid uuid := auth.uid();
  v_row public.uni_notification_prefs;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if p_kind not in ('news', 'message', 'goal', 'red_card', 'result', 'price_change') then
    raise exception 'bad_kind';
  end if;

  insert into public.uni_notification_prefs (user_id) values (v_uid)
    on conflict (user_id) do nothing;

  execute format(
    'update public.uni_notification_prefs set %I = $1, updated_at = now() where user_id = $2',
    p_kind
  ) using coalesce(p_enabled, true), v_uid;

  select * into v_row from public.uni_notification_prefs where user_id = v_uid;
  return v_row;
end;
$$;

-- ---------------------------------------------------------------------------
-- 3. bulk price rise (admin only)
-- ---------------------------------------------------------------------------
-- p_percent is a percentage in [5, 20]. Returns how many players moved.
create or replace function public.uni_admin_apply_price_change(p_percent numeric)
returns integer
language plpgsql
security definer
set search_path = public, app
as $$
declare
  v_affected integer := 0;
  v_pct      numeric := round(coalesce(p_percent, 0), 1);
begin
  if not app.is_admin() then
    raise exception 'admin_only';
  end if;
  if v_pct < 5 or v_pct > 20 then
    raise exception 'percent_out_of_range';
  end if;

  -- `p.price` on the right-hand side is the pre-update value, so the delta is
  -- exactly the rise that was applied.
  update public.uni_players p
     set price = least(round(p.price * (1 + v_pct / 100.0), 1), 15.0),
         price_change =
           least(round(p.price * (1 + v_pct / 100.0), 1), 15.0) - p.price
   where p.is_active;
  get diagnostics v_affected = row_count;

  -- One message per squad owner for this batch. The random suffix means a
  -- second call is a genuinely new announcement, never a duplicate of this one.
  perform app.uni_notify_managers(
    'price_change',
    'Prices updated',
    'Player prices rose by ' || trim(to_char(v_pct, 'FM999990')) || '%.',
    '/',
    'price:' || gen_random_uuid()
  );

  return v_affected;
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. grants
-- ---------------------------------------------------------------------------
revoke all on function public.uni_admin_apply_price_change(numeric) from public;
grant execute on function public.uni_admin_apply_price_change(numeric) to authenticated;
