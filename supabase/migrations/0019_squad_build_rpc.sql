-- 0019 — atomic first-time squad build
--
-- Audit of the old "pick one by one" flow found three real problems:
--   1. every tap wrote to the server immediately, so a mispick could not be
--      undone (removal was disabled once the squad was complete) and a failed
--      15th pick left a half-built squad;
--   2. budget / quota / batch checks happened per player, so the user only
--      discovered the final combination was over budget at the end;
--   3. the lineup was saved in a second call, so a squad could exist with no
--      XI and no captain.
--
-- `create_squad` takes the whole 15-man intent (players + XI + bench + C/V),
-- validates it with the same rules as the single-player RPCs, and writes the
-- squad and the lineup in ONE transaction: either everything lands or nothing
-- does. The builder screen stages the picks locally and calls this once.

create or replace function app.create_squad(
  p_player_ids uuid[],
  p_starters uuid[],
  p_bench uuid[],
  p_captain uuid,
  p_vice uuid
)
returns jsonb
language plpgsql
security definer
set search_path to 'app'
as $function$
declare
  v_entry app.entries;
  v_gw app.gameweeks;
  v_count int;
  v_distinct int;
  v_gk int;
  v_def int;
  v_mid int;
  v_fwd int;
  v_max_club int;
  v_spent numeric;
begin
  select * into v_entry from app.entries where user_id = auth.uid();
  if v_entry is null then raise exception 'no_fantasy_entry'; end if;

  -- the earliest gameweek still accepting lineups (the open window)
  select * into v_gw
    from app.gameweeks
   where deadline_at > now()
   order by number
   limit 1;
  if v_gw is null then raise exception 'no_open_gameweek'; end if;

  -- first-time only: an existing squad must go through transfers instead
  if exists (select 1 from app.squad_players where entry_id = v_entry.id) then
    raise exception 'squad_not_empty';
  end if;

  if coalesce(array_length(p_player_ids, 1), 0) <> 15 then
    raise exception 'squad_size_must_be_15';
  end if;

  select count(distinct x) into v_distinct from unnest(p_player_ids) x;
  if v_distinct <> 15 then raise exception 'duplicate_player'; end if;

  select count(*) into v_count from app.players where id = any(p_player_ids);
  if v_count <> 15 then raise exception 'player_not_found'; end if;

  if exists (
    select 1 from app.players
     where id = any(p_player_ids) and status = 'unavailable'
  ) then
    raise exception 'player_unavailable';
  end if;

  select count(*) filter (where position = 'GK'),
         count(*) filter (where position = 'DEF'),
         count(*) filter (where position = 'MID'),
         count(*) filter (where position = 'FWD')
    into v_gk, v_def, v_mid, v_fwd
    from app.players
   where id = any(p_player_ids);

  if v_gk <> 2 or v_def <> 5 or v_mid <> 5 or v_fwd <> 3 then
    raise exception 'position_quota_reached';
  end if;

  select coalesce(max(c), 0) into v_max_club
    from (
      select count(*) c
        from app.players
       where id = any(p_player_ids)
       group by team_id
    ) t;
  if v_max_club > 4 then raise exception 'max_4_per_batch'; end if;

  select coalesce(sum(price), 0) into v_spent
    from app.players where id = any(p_player_ids);
  if v_spent > 100.0 then raise exception 'not_enough_budget'; end if;

  insert into app.squad_players(entry_id, player_id, purchased_price, purchased_gw)
  select v_entry.id, p.id, p.price, v_gw.number
    from app.players p
   where p.id = any(p_player_ids);

  -- same validator the "save lineup" button uses: exact 15, legal formation,
  -- captain + vice distinct and among the starters. Raises => the squad insert
  -- above is rolled back with it.
  perform app.validate_and_save_lineup(
    v_gw.id, p_captain, p_vice, null::app.chip_type, p_starters, p_bench
  );

  return jsonb_build_object(
    'ok', true,
    'entry_id', v_entry.id,
    'gameweek_id', v_gw.id,
    'spent', v_spent,
    'bank', 100.0 - v_spent
  );
end;
$function$;

create or replace function public.create_squad(
  p_player_ids uuid[],
  p_starters uuid[],
  p_bench uuid[],
  p_captain uuid,
  p_vice uuid
)
returns jsonb
language sql
security definer
set search_path = app, public
as $function$
  select app.create_squad(p_player_ids, p_starters, p_bench, p_captain, p_vice);
$function$;

grant execute on function
  public.create_squad(uuid[], uuid[], uuid[], uuid, uuid)
to authenticated;

notify pgrst, 'reload schema';