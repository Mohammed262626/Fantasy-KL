-- 0017 — a new entry joins the *open* gameweek, not the last one
--
-- `create_my_entry` used `max(number)`, so with the calendar set up ahead of
-- time (GW1 open, GW2 scheduled) a manager creating a team today would be
-- marked as joining GW2 and score 0 in GW1.

create or replace function app.create_my_entry(p_name text)
returns app.entries
language plpgsql
security definer
set search_path = app, public
as $$
declare
  v_entry app.entries;
  v_open_gw int;
begin
  if exists (select 1 from app.entries where user_id = auth.uid()) then
    raise exception 'entry already exists';
  end if;

  -- the earliest gameweek still accepting lineups; fall back to the last
  -- number when the season has not been scheduled yet
  select min(number) into v_open_gw
    from app.gameweeks
   where deadline_at > now();

  if v_open_gw is null then
    select max(number) into v_open_gw from app.gameweeks;
  end if;

  insert into app.entries (user_id, name, joined_gw, free_transfers_bank)
  values (auth.uid(), p_name, coalesce(v_open_gw, 0), 1)
  returning * into v_entry;

  return v_entry;
end;
$$;

grant execute on function app.create_my_entry(text) to authenticated;

notify pgrst, 'reload schema';