-- 0015 — fix which redirected row carries the owned B30 midfielder
--
-- 0014 retired the *fifth* midfielder by creation order, which happened to be
-- the placeholder that six managers actually own (أنس صالح, 6 squads / 7
-- lineups). The roster names landed on unowned rows instead.
--
-- This swaps the two identities so the roster name sits on the owned row
-- (managers keep their player) and the retired row keeps the placeholder name
-- with zero squads. Nothing is deleted: stat/lineup rows reference both.

do $$
declare
  v_team uuid;
  v_owned uuid;
  v_free uuid;
begin
  select id into v_team from app.real_teams where short_code = 'B30';
  if v_team is null then
    return;
  end if;

  select id into v_owned
    from app.players
   where team_id = v_team and position = 'MID' and name = 'أنس صالح'
     and status = 'unavailable'
   limit 1;

  select id into v_free
    from app.players
   where team_id = v_team and position = 'MID' and name = 'حسن عجورة'
   limit 1;

  if v_owned is null or v_free is null then
    raise notice 'B30 mid fix already applied or not applicable';
    return;
  end if;

  -- only when the roster-named row is nobody's player
  if exists (select 1 from app.squad_players where player_id = v_free) then
    raise notice 'unexpected ownership on the roster row — skipped';
    return;
  end if;

  update app.players set name = 'حسن عجورة', price = 7.0, status = 'available'
   where id = v_owned;

  update app.players set name = 'أنس صالح', price = 4.7, status = 'unavailable'
   where id = v_free;

  raise notice 'B30 midfielder ownership swapped onto the roster name';
end;
$$;

notify pgrst, 'reload schema';