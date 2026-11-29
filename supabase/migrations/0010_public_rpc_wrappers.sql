-- 0010 — public RPC wrappers
--
-- PostgREST only exposes the `public` schema (`PGRST_DB_SCHEMAS=public`), but
-- every RPC lives in `app`. Without these thin wrappers every `db.rpc(...)`
-- from the app fails with PGRST202 ("function not found").
--
-- The wrappers delegate to the real implementations, so the app schema stays
-- private and all validations still run.
--
-- `p_chip` is text here so the public signature does not depend on an enum in
-- a non-exposed schema; it is cast inside.

create or replace function public.apply_transfers(
  p_transfers jsonb,
  p_chip text default null,
  p_batch_id uuid default null,
  p_gameweek_id uuid default null
)
returns jsonb
language sql
security definer
set search_path = app, public
as $function$
  select app.apply_transfers(
    p_transfers,
    nullif(p_chip, '')::app.chip_type,
    p_batch_id,
    p_gameweek_id
  );
$function$;

create or replace function public.create_my_entry(p_name text)
returns jsonb
language sql
security definer
set search_path = app, public
as $function$
  select to_jsonb(app.create_my_entry(p_name));
$function$;

create or replace function public.squad_add_player(p_player_id uuid)
returns jsonb
language sql
security definer
set search_path = app, public
as $function$
  select to_jsonb(app.squad_add_player(p_player_id));
$function$;

create or replace function public.squad_remove_player(p_player_id uuid)
returns void
language sql
security definer
set search_path = app, public
as $function$
  select app.squad_remove_player(p_player_id);
$function$;

create or replace function public.validate_and_save_lineup(
  p_gameweek_id uuid,
  p_captain uuid,
  p_vice uuid,
  p_chip text,
  p_starters uuid[],
  p_bench uuid[]
)
returns jsonb
language sql
security definer
set search_path = app, public
as $function$
  select to_jsonb(app.validate_and_save_lineup(
    p_gameweek_id,
    p_captain,
    p_vice,
    nullif(p_chip, '')::app.chip_type,
    p_starters,
    p_bench
  ));
$function$;

grant execute on function
  public.apply_transfers(jsonb, text, uuid, uuid),
  public.create_my_entry(text),
  public.squad_add_player(uuid),
  public.squad_remove_player(uuid),
  public.validate_and_save_lineup(uuid, uuid, uuid, text, uuid[], uuid[])
to authenticated;

notify pgrst, 'reload schema';