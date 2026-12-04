-- 0014 — real roster for Batch 30 (B30)
--
-- The batch shipped with placeholder players. Three of them are already owned
-- by managers (one GK, one DEF, one MID), so nothing is deleted: the existing
-- rows are renamed in place to keep every squad, lineup and stat row valid.
-- The four missing players are inserted, and the surplus midfielder is retired
-- if it carries any history.
--
-- Prices follow the position bands agreed for the roster (option C).

do $$
declare
  v_team uuid;
  v_mid_names text[];
  v_left uuid;
  v_has_history boolean;
begin
  select id into v_team from app.real_teams where short_code = 'B30';
  if v_team is null then
    raise notice 'B30 team missing — skipped';
    return;
  end if;

  -- idempotent: bail out if the roster is already in place
  if exists (
    select 1 from app.players
     where team_id = v_team and name = 'تاج السر حاج حمد'
  ) then
    raise notice 'B30 roster already applied';
    return;
  end if;

  -- ---------------------------------------------------------------- GK (3)
  with ranked as (
    select id, row_number() over (order by created_at, id) rn
      from app.players where team_id = v_team and position = 'GK'
  ), roster(rn, name, price) as (
    values (1, 'تاج السر حاج حمد', 4.0),
           (2, 'أمجد عز الدين',    4.3)
  )
  update app.players p
     set name = r.name, price = r.price
    from ranked k join roster r on r.rn = k.rn
   where p.id = k.id;

  insert into app.players (team_id, name, position, price, status)
  select v_team, 'العاقب يوسف', 'GK', 4.5, 'available'
  where not exists (
    select 1 from app.players where team_id = v_team and name = 'العاقب يوسف'
  );

  -- --------------------------------------------------------------- DEF (6)
  with ranked as (
    select id, row_number() over (order by created_at, id) rn
      from app.players where team_id = v_team and position = 'DEF'
  ), roster(rn, name, price) as (
    values (1, 'محمد بشير',            4.5),
           (2, 'قصي أسامة',             5.0),
           (3, 'يوسف العشاي',           5.4),
           (4, 'علاء الدين الخليفة',    5.8),
           (5, 'مصطفى صلاح الدين',      6.0)
  )
  update app.players p
     set name = r.name, price = r.price
    from ranked k join roster r on r.rn = k.rn
   where p.id = k.id;

  insert into app.players (team_id, name, position, price, status)
  select v_team, 'إبراهيم الحاج', 'DEF', 4.8, 'available'
  where not exists (
    select 1 from app.players where team_id = v_team and name = 'إبراهيم الحاج'
  );

  -- --------------------------------------------------------------- MID (4)
  v_mid_names := array['آصف عبد الله', 'مازن عمر', 'محمد عبده', 'حسن عجورة'];

  with ranked as (
    select id, row_number() over (order by created_at, id) rn
      from app.players where team_id = v_team and position = 'MID'
  ), roster(rn, name, price) as (
    values (1, 'آصف عبد الله', 5.0),
           (2, 'مازن عمر',     5.6),
           (3, 'محمد عبده',    6.2),
           (4, 'حسن عجورة',    7.0)
  )
  update app.players p
     set name = r.name, price = r.price
    from ranked k join roster r on r.rn = k.rn
   where p.id = k.id;

  -- the surplus midfielder: retire it if it carries history, else drop it
  select id into v_left
    from app.players
   where team_id = v_team and position = 'MID' and name <> all (v_mid_names)
   order by created_at, id
   limit 1;

  if v_left is not null then
    select exists (select 1 from app.squad_players where player_id = v_left)
        or exists (select 1 from app.lineup_players where player_id = v_left)
        or exists (select 1 from app.player_gameweek_stats where player_id = v_left)
      into v_has_history;

    if v_has_history then
      update app.players set status = 'unavailable' where id = v_left;
    else
      delete from app.players where id = v_left;
    end if;
  end if;

  -- --------------------------------------------------------------- FWD (6)
  with ranked as (
    select id, row_number() over (order by created_at, id) rn
      from app.players where team_id = v_team and position = 'FWD'
  ), roster(rn, name, price) as (
    values (1, 'فارس عبد السلام',   6.0),
           (2, 'باسل الجيلي',       6.8),
           (3, 'بدر الزمان جعفر',   7.5),
           (4, 'مزمل عمر',          8.2)
  )
  update app.players p
     set name = r.name, price = r.price
    from ranked k join roster r on r.rn = k.rn
   where p.id = k.id;

  insert into app.players (team_id, name, position, price, status)
  select v_team, n.name, 'FWD', n.price, 'available'
    from (values ('علي عثمان', 9.0), ('أمجد إسماعيل', 10.0)) as n(name, price)
   where not exists (
     select 1 from app.players where team_id = v_team and name = n.name
   );

  raise notice 'B30 roster applied';
end;
$$;

notify pgrst, 'reload schema';