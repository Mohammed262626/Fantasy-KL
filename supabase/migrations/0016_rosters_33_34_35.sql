-- 0016 — real rosters for batches 33, 34 and 35
--
-- Same approach as B30: the existing rows are placeholders and some are owned
-- by managers (lineup/stat rows reference players, so deleting is not an
-- option). Each roster name is mapped onto the oldest leftover row of the same
-- position, and only genuinely missing players are inserted.
--
-- Rows that no longer belong to the roster are retired: deleted when they have
-- no squad/lineup/stat history, otherwise marked `unavailable`.
--
-- Prices follow the agreed position bands (option C).

create or replace function app._roster_apply(
  p_team uuid,
  p_pos app.position,
  p_names text[],
  p_prices numeric[]
) returns void
language plpgsql
as $$
declare
  i int;
  v_id uuid;
begin
  for i in 1..array_length(p_names, 1) loop
    select id into v_id
      from app.players
     where team_id = p_team
       and position = p_pos
       and name <> all (p_names)
     order by created_at, id
     limit 1;

    if v_id is null then
      insert into app.players (team_id, name, position, price, status)
      values (p_team, p_names[i], p_pos, p_prices[i], 'available');
    else
      update app.players
         set name = p_names[i], price = p_prices[i], status = 'available'
       where id = v_id;
    end if;
  end loop;
end;
$$;

create or replace function app._roster_retire(
  p_team uuid,
  p_pos app.position,
  p_names text[]
) returns int
language plpgsql
as $$
declare
  v_leftovers uuid[];
  v_id uuid;
  v_retired int := 0;
  v_has_history boolean;
begin
  -- snapshot first: a retired row keeps its name, so re-querying inside a loop
  -- would pick it up again forever
  select array_agg(id order by created_at, id) into v_leftovers
    from app.players
   where team_id = p_team
     and position = p_pos
     and name <> all (p_names);

  if v_leftovers is null then
    return 0;
  end if;

  foreach v_id in array v_leftovers loop
    select exists (select 1 from app.squad_players where player_id = v_id)
        or exists (select 1 from app.lineup_players where player_id = v_id)
        or exists (select 1 from app.player_gameweek_stats where player_id = v_id)
      into v_has_history;

    if v_has_history then
      update app.players set status = 'unavailable' where id = v_id;
    else
      delete from app.players where id = v_id;
    end if;
    v_retired := v_retired + 1;
  end loop;

  return v_retired;
end;
$$;

do $$
declare
  v_b33 uuid; v_b34 uuid; v_b35 uuid;
begin
  select id into v_b33 from app.real_teams where short_code = 'B33';
  select id into v_b34 from app.real_teams where short_code = 'B34';
  select id into v_b35 from app.real_teams where short_code = 'B35';

  if v_b33 is null or v_b34 is null or v_b35 is null then
    raise notice 'one of B33/B34/B35 is missing — skipped';
    return;
  end if;

  -- idempotent guard
  if exists (select 1 from app.players where team_id = v_b35 and name = 'ابوبكر موسى') then
    raise notice 'rosters already applied';
    return;
  end if;

  -- =========================================================== BATCH 33
  -- 1 GK / 5 DEF / 7 MID / 7 FWD
  perform app._roster_apply(v_b33, 'GK',
    array['قصي فتح الرحمن'],
    array[4.0]::numeric[]);

  perform app._roster_apply(v_b33, 'DEF',
    array['مجتبى علي', 'صفوان تاج الدين', 'محمد عباس', 'أنس عبد الله', 'صديق بابكر'],
    array[4.5, 4.8, 5.2, 5.6, 6.0]::numeric[]);

  perform app._roster_apply(v_b33, 'MID',
    array['منيب محمد', 'عبد الناصر علي', 'محمد موسى', 'صلاح جمال',
          'محمد عبد الله', 'محمد عثمان كجراي', 'عبد الرحمن أحمد'],
    array[5.0, 5.4, 5.8, 6.0, 6.4, 6.8, 7.0]::numeric[]);

  perform app._roster_apply(v_b33, 'FWD',
    array['عبد الرحيم أبا يزيد', 'فتح الرحمن إسماعيل', 'محمد عبد الرحمن',
          'مصطفى بدر الدين', 'أحمد عز الدين', 'محمد إسماعيل', 'عبد الوهاب خالد'],
    array[6.0, 6.6, 7.0, 7.6, 8.2, 9.0, 10.0]::numeric[]);

  perform app._roster_retire(v_b33, 'GK',
    array['قصي فتح الرحمن']);
  perform app._roster_retire(v_b33, 'DEF',
    array['مجتبى علي', 'صفوان تاج الدين', 'محمد عباس', 'أنس عبد الله', 'صديق بابكر']);
  perform app._roster_retire(v_b33, 'MID',
    array['منيب محمد', 'عبد الناصر علي', 'محمد موسى', 'صلاح جمال',
          'محمد عبد الله', 'محمد عثمان كجراي', 'عبد الرحمن أحمد']);
  perform app._roster_retire(v_b33, 'FWD',
    array['عبد الرحيم أبا يزيد', 'فتح الرحمن إسماعيل', 'محمد عبد الرحمن',
          'مصطفى بدر الدين', 'أحمد عز الدين', 'محمد إسماعيل', 'عبد الوهاب خالد']);

  -- =========================================================== BATCH 34
  -- 2 GK / 8 DEF / 6 MID / 4 FWD
  perform app._roster_apply(v_b34, 'GK',
    array['طارق', 'أنس'],
    array[4.0, 4.3]::numeric[]);

  perform app._roster_apply(v_b34, 'DEF',
    array['محمد مأمون', 'مشعل', 'محمد عبدالناصر', 'عباس', 'الأمين',
          'ذا النون', 'معاذ حسين', 'صالح'],
    array[4.5, 4.7, 5.0, 5.2, 5.4, 5.6, 5.8, 6.0]::numeric[]);

  perform app._roster_apply(v_b34, 'MID',
    array['أحمد إبراهيم', 'حازم عبدالمنعم', 'حسن موسى', 'ساجد', 'حاتم', 'يهوذا'],
    array[5.0, 5.4, 5.8, 6.2, 6.6, 7.0]::numeric[]);

  perform app._roster_apply(v_b34, 'FWD',
    array['نافع', 'محمد الرشيد', 'جعفر', 'أحمد حامد'],
    array[6.0, 7.0, 8.2, 9.2]::numeric[]);

  perform app._roster_retire(v_b34, 'GK', array['طارق', 'أنس']);
  perform app._roster_retire(v_b34, 'DEF',
    array['محمد مأمون', 'مشعل', 'محمد عبدالناصر', 'عباس', 'الأمين',
          'ذا النون', 'معاذ حسين', 'صالح']);
  perform app._roster_retire(v_b34, 'MID',
    array['أحمد إبراهيم', 'حازم عبدالمنعم', 'حسن موسى', 'ساجد', 'حاتم', 'يهوذا']);
  perform app._roster_retire(v_b34, 'FWD',
    array['نافع', 'محمد الرشيد', 'جعفر', 'أحمد حامد']);

  -- =========================================================== BATCH 35
  -- 1 GK / 6 DEF / 7 MID / 6 FWD  (the list names a single goalkeeper)
  perform app._roster_apply(v_b35, 'GK',
    array['ابوبكر موسى'],
    array[4.0]::numeric[]);

  perform app._roster_apply(v_b35, 'DEF',
    array['علم الدين طه', 'صلاح الدين محمد', 'بليغ حمزة',
          'محمد حامد', 'محمد عصام', 'الأمين محمد'],
    array[4.5, 4.8, 5.2, 5.6, 5.8, 6.0]::numeric[]);

  perform app._roster_apply(v_b35, 'MID',
    array['الرشيد عمر', 'محمد مأمون', 'نصر الدين', 'الأمين موسى',
          'عبدالقادر عمار', 'حسان حامد', 'محمد هاشم'],
    array[5.0, 5.4, 5.8, 6.0, 6.4, 6.8, 7.0]::numeric[]);

  perform app._roster_apply(v_b35, 'FWD',
    array['عباس أحمد', 'أحمد حسان', 'عثمان محجوب',
          'صويلح صالح', 'محمد ياسر', 'عز الدين محمد'],
    array[6.0, 6.8, 7.6, 8.4, 9.2, 10.0]::numeric[]);

  -- one keeper only in the list: retire the surplus, keep the roster one
  perform app._roster_retire(v_b35, 'GK', array['ابوبكر موسى']);
  perform app._roster_retire(v_b35, 'DEF',
    array['علم الدين طه', 'صلاح الدين محمد', 'بليغ حمزة',
          'محمد حامد', 'محمد عصام', 'الأمين محمد']);
  perform app._roster_retire(v_b35, 'MID',
    array['الرشيد عمر', 'محمد مأمون', 'نصر الدين', 'الأمين موسى',
          'عبدالقادر عمار', 'حسان حامد', 'محمد هاشم']);
  perform app._roster_retire(v_b35, 'FWD',
    array['عباس أحمد', 'أحمد حسان', 'عثمان محجوب',
          'صويلح صالح', 'محمد ياسر', 'عز الدين محمد']);

  raise notice 'B33/B34/B35 rosters applied';
end;
$$;

drop function if exists app._roster_apply(uuid, app.position, text[], numeric[]);
drop function if exists app._roster_retire(uuid, app.position, text[]);

notify pgrst, 'reload schema';