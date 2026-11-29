-- 0011 — admin operations
--
-- Bulk stat entry for the admin web panel. PostgREST exposes `public`, so the
-- real function lives in `app` and a thin wrapper is created here.

-- Admin-managed tables: table privileges are needed on top of the RLS admin
-- policies (authenticated only had SELECT). RLS keeps these admin-only.
grant insert, update, delete on
  app.real_teams, app.players, app.gameweeks, app.fixtures, app.player_gameweek_stats
to authenticated;

create or replace function app.admin_save_stats(p_fixture_id uuid, p_stats jsonb)
returns int
language plpgsql
security definer
set search_path = app, public
as $function$
declare
  v_row jsonb;
  v_count int := 0;
begin
  if not app.is_admin() then
    raise exception 'admin_only';
  end if;
  if not exists (select 1 from app.fixtures where id = p_fixture_id) then
    raise exception 'fixture_not_found';
  end if;
  if p_stats is null or jsonb_typeof(p_stats) <> 'array' then
    raise exception 'invalid_stats';
  end if;

  for v_row in select * from jsonb_array_elements(p_stats) loop
    if (v_row->>'player_id') is null then
      continue;
    end if;
    insert into app.player_gameweek_stats (
      fixture_id, player_id, played, was_starter, goals, own_goals,
      assists, saves, conceded, yellow_cards, red_cards, motm
    ) values (
      p_fixture_id,
      (v_row->>'player_id')::uuid,
      coalesce((v_row->>'played')::bool, false),
      coalesce((v_row->>'was_starter')::bool, false),
      coalesce((v_row->>'goals')::int, 0),
      coalesce((v_row->>'own_goals')::int, 0),
      coalesce((v_row->>'assists')::int, 0),
      coalesce((v_row->>'saves')::int, 0),
      coalesce((v_row->>'conceded')::int, 0),
      coalesce((v_row->>'yellow_cards')::int, 0),
      coalesce((v_row->>'red_cards')::int, 0),
      coalesce((v_row->>'motm')::bool, false)
    )
    on conflict (fixture_id, player_id) do update set
      played = excluded.played,
      was_starter = excluded.was_starter,
      goals = excluded.goals,
      own_goals = excluded.own_goals,
      assists = excluded.assists,
      saves = excluded.saves,
      conceded = excluded.conceded,
      yellow_cards = excluded.yellow_cards,
      red_cards = excluded.red_cards,
      motm = excluded.motm;
    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$function$;

grant execute on function app.admin_save_stats(uuid, jsonb) to authenticated;

create or replace function public.admin_save_stats(p_fixture_id uuid, p_stats jsonb)
returns int
language sql
security definer
set search_path = app, public
as $function$
  select app.admin_save_stats(p_fixture_id, p_stats);
$function$;

grant execute on function public.admin_save_stats(uuid, jsonb) to authenticated;

notify pgrst, 'reload schema';