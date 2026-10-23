-- KaMSA Fantasy — install MOMO's 15-player squad (run in the Supabase SQL Editor)
-- Creates MOMO's entry if missing, clears any old squad/lineup, then picks a
-- legal 15-man squad: 2 GK / 5 DEF / 5 MID / 3 FWD, <=3 per real team, <=£100m.
-- After running: open the app, hot restart (R). The pitch auto-fills a 4-4-2
-- and you press "حفظ التشكيلة" to save the lineup for the open gameweek.

do $$
declare
  v_entry uuid;
  v_positions text[] := array['GK', 'DEF', 'MID', 'FWD'];
  v_needed int[] := array[2, 5, 5, 3];
  v_pid uuid;
  v_price numeric;
  v_chosen uuid[] := '{}';
  v_spent numeric := 0;
  pi int;
  n int;
begin
  -- 1. locate (or create) MOMO's fantasy entry
  select e.id into v_entry
  from app.entries e
  join app.profiles pr on pr.id = e.user_id
  where pr.username = 'MOMO'
  order by e.joined_gw
  limit 1;

  if v_entry is null then
    insert into app.entries(user_id, name, joined_gw, free_transfers_bank, total_points)
    select pr.id, 'فريق مومو', 1, 1, 0
    from app.profiles pr
    where pr.username = 'MOMO'
    returning id into v_entry;
  end if;

  if v_entry is null then
    raise exception 'MOMO profile not found (username = ''MOMO'')';
  end if;

  -- 2. clear the old squad + any saved lineups for this entry
  delete from app.lineup_players
   where lineup_id in (select id from app.lineups where entry_id = v_entry);
  delete from app.lineups where entry_id = v_entry;
  delete from app.squad_players where entry_id = v_entry;

  -- 3. buy 15 players: cheapest legal pick per slot, <=3 per real team
  for pi in 1..array_length(v_positions, 1) loop
    for n in 1..v_needed[pi] loop
      select p.id, p.price into v_pid, v_price
      from app.players p
      where p."position"::text = v_positions[pi]
        and p.status = 'available'
        and not (p.id = any(v_chosen))
        and (select count(*)
               from app.squad_players sp
               join app.players q on q.id = sp.player_id
              where sp.entry_id = v_entry and q.team_id = p.team_id) < 3
      order by p.price asc, p.id
      limit 1;

      if v_pid is null then
        raise exception 'not enough players for % slot %', v_positions[pi], n;
      end if;

      insert into app.squad_players(entry_id, player_id, purchased_price, purchased_gw)
      values (v_entry, v_pid, v_price, 1);

      v_chosen := array_append(v_chosen, v_pid);
      v_spent := v_spent + v_price;
    end loop;
  end loop;

  raise notice 'MOMO squad installed: % players, spend = £%m', array_length(v_chosen, 1), v_spent;
end $$;

-- 4. verify
select p."position"::text as position, count(*), round(sum(sp.purchased_price), 1) as spend
from app.squad_players sp
join app.players p on p.id = sp.player_id
join app.profiles pr on pr.id = (select user_id from app.entries where id = sp.entry_id)
where pr.username = 'MOMO'
group by p."position"::text
order by p."position"::text;
