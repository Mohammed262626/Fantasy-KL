-- =========================================================
-- 0070 — Match winner predictions (for fun, no points)
-- =========================================================
-- One prediction per manager per fixture: home win, draw or away win.
-- Predictions stay open until kick-off (or until the match leaves the
-- `scheduled` state) and can be changed freely before then.
--
--   public.uni_match_predictions   the picks (RLS: own rows only)
--   public.uni_match_prediction()  own pick + crowd counts for one fixture
--   public.uni_set_match_prediction()  save/change a pick before kick-off
--
-- The feature is purely for fun: nothing here touches squad points.

create table if not exists public.uni_match_predictions (
  fixture_id uuid not null references public.uni_fixtures(id) on delete cascade,
  user_id    uuid not null references auth.users(id) on delete cascade,
  pick       text not null check (pick in ('home', 'draw', 'away')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (fixture_id, user_id)
);

create index if not exists uni_match_predictions_fixture_idx
  on public.uni_match_predictions(fixture_id);

alter table public.uni_match_predictions enable row level security;

-- A manager reads only their own pick. Crowd totals come from the RPC below,
-- which never exposes other managers' identities.
drop policy if exists uni_match_predictions_read on public.uni_match_predictions;
create policy uni_match_predictions_read on public.uni_match_predictions
  for select to authenticated
  using (user_id = auth.uid() or app.is_admin());

grant select on public.uni_match_predictions to authenticated;
grant all on public.uni_match_predictions to service_role;

-- ---------------------------------------------------------------------------
-- Summary: your pick + how everyone voted + whether voting is closed.
-- ---------------------------------------------------------------------------
create or replace function public.uni_match_prediction(p_fixture uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, auth
as $$
  with f as (
    select id, kickoff_at, status
    from public.uni_fixtures
    where id = p_fixture
  ),
  c as (
    select
      count(*) filter (where pick = 'home') as home,
      count(*) filter (where pick = 'draw') as draw,
      count(*) filter (where pick = 'away') as away,
      count(*) as total
    from public.uni_match_predictions
    where fixture_id = p_fixture
  )
  select jsonb_build_object(
    'pick', (
      select pick from public.uni_match_predictions
      where fixture_id = p_fixture and user_id = auth.uid()
    ),
    'home', c.home,
    'draw', c.draw,
    'away', c.away,
    'total', c.total,
    'locked', not exists (
      select 1 from f
      where kickoff_at > now() and status = 'scheduled'
    )
  )
  from c;
$$;

revoke all on function public.uni_match_prediction(uuid) from public;
grant execute on function public.uni_match_prediction(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Save / change a pick. Rejected once the match has started.
-- ---------------------------------------------------------------------------
create or replace function public.uni_set_match_prediction(
  p_fixture uuid,
  p_pick    text
) returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_uid     uuid := auth.uid();
  v_fixture public.uni_fixtures%rowtype;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if p_pick not in ('home', 'draw', 'away') then
    raise exception 'bad_pick';
  end if;

  select * into v_fixture from public.uni_fixtures where id = p_fixture;
  if not found then
    raise exception 'fixture_not_found';
  end if;
  if v_fixture.status <> 'scheduled' or v_fixture.kickoff_at <= now() then
    raise exception 'predictions_closed';
  end if;

  insert into public.uni_match_predictions (fixture_id, user_id, pick)
  values (p_fixture, v_uid, p_pick)
  on conflict (fixture_id, user_id)
  do update set pick = excluded.pick, updated_at = now();

  return public.uni_match_prediction(p_fixture);
end;
$$;

revoke all on function public.uni_set_match_prediction(uuid, text) from public;
grant execute on function public.uni_set_match_prediction(uuid, text) to authenticated;
