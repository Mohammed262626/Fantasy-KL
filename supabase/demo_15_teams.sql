-- KaMSA Fantasy — rebuild ONLY the 5 demo teams on the 15-man format
-- Rebuilds each demo squad (2 GK / 5 DEF / 5 MID / 3 FWD, <=3 per real team,
-- <=£100m), its GW1 lineup (11 starters + 4 bench, captain + vice), its GW1
-- result, and a couple of GW2 same-position transfers.
--
-- Each demo team uses a different formation so the demo leaderboard has
-- realistic variety instead of five identical scores:
--   demo_1 4-4-2 | demo_2 4-3-3 | demo_3 3-5-2 | demo_4 5-3-2 | demo_5 4-5-1
--
-- MOMO ('فريق تجريبي 1', username 'MOMO') is deliberately NOT touched.
-- Uses the points already stored in app.player_gameweek_stats (position-aware).

do $$
declare
  v_gw1 uuid;
  v_gw2 uuid;
  v_entry uuid;
  v_lineup uuid;
  v_base int;
  v_positions text[] := array['GK','DEF','MID','FWD'];
  v_needed int[] := array[2,5,5,3];
  v_forms text[] := array['442','433','352','532','451'];
  v_form text;
  v_def int;
  v_mid int;
  v_fwd int;
  v_pid uuid;
  v_price numeric;
  v_chosen uuid[];
  v_spent numeric;
  v_starters uuid[];
  v_bench uuid[];
  v_cap uuid;
  v_vice uuid;
  v_out uuid;
  v_in uuid;
  v_pos text;
  r record;
  seq int := 0;
  pi int;
  n int;
begin
  select id into v_gw1 from app.gameweeks where number = 1;
  select id into v_gw2 from app.gameweeks where number = 2;

  for r in
    select e.id as entry_id, pr.username
    from app.entries e
    join app.profiles pr on pr.id = e.user_id
    where left(pr.username, 5) = 'demo_'
    order by pr.username
  loop
    v_entry := r.entry_id;
    seq := seq + 1;

    delete from app.transfers where entry_id = v_entry;
    delete from app.lineup_players where lineup_id in (select id from app.lineups where entry_id = v_entry);
    delete from app.lineups where entry_id = v_entry;
    delete from app.entry_gameweek_results where entry_id = v_entry;
    delete from app.squad_players where entry_id = v_entry;

    v_chosen := '{}';
    v_spent := 0;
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

    if v_spent > 100.0 then
      raise exception 'demo squad over budget: %', v_spent;
    end if;

    -- pick this team's formation (rotates across the 5 demo teams)
    v_form := v_forms[((seq - 1) % array_length(v_forms, 1)) + 1];
    v_def := case v_form when '442' then 4 when '433' then 4 when '352' then 3 when '532' then 5 else 4 end;
    v_mid := case v_form when '442' then 4 when '433' then 3 when '352' then 5 when '532' then 3 else 5 end;
    v_fwd := case v_form when '442' then 2 when '433' then 3 when '352' then 2 when '532' then 2 else 1 end;

    -- starters = strongest players in each position for this formation
    with ranked as (
      select sp.player_id, p."position"::text as pos, sp.purchased_price,
             row_number() over (partition by p."position"::text
                                order by sp.purchased_price desc, sp.player_id) as rn
      from app.squad_players sp
      join app.players p on p.id = sp.player_id
      where sp.entry_id = v_entry
    )
    select array_agg(player_id order by case pos when 'GK' then 0 when 'DEF' then 1 when 'MID' then 2 else 3 end,
                                          purchased_price desc)
    into v_starters
    from ranked
    where (pos = 'GK' and rn <= 1) or (pos = 'DEF' and rn <= v_def)
       or (pos = 'MID' and rn <= v_mid) or (pos = 'FWD' and rn <= v_fwd);

    -- bench = the remaining 4 (always includes the backup keeper)
    select array_agg(sp.player_id order by case p."position"::text
                            when 'GK' then 0 when 'DEF' then 1 when 'MID' then 2 else 3 end,
                            sp.purchased_price desc)
    into v_bench
    from app.squad_players sp
    join app.players p on p.id = sp.player_id
    where sp.entry_id = v_entry and not (sp.player_id = any(v_starters));

    select player_id into v_cap
    from app.squad_players
    where entry_id = v_entry and player_id = any(v_starters)
    order by purchased_price desc limit 1;

    select player_id into v_vice
    from app.squad_players
    where entry_id = v_entry and player_id = any(v_starters) and player_id <> v_cap
    order by purchased_price desc limit 1;

    insert into app.lineups(entry_id, gameweek_id, captain_player_id, vice_player_id, on_time, chip)
    values (v_entry, v_gw1, v_cap, v_vice, true, null)
    returning id into v_lineup;

    insert into app.lineup_players(lineup_id, player_id, is_starter, slot)
    select v_lineup, t.pid, true, t.ord::int
    from unnest(v_starters) with ordinality as t(pid, ord);

    insert into app.lineup_players(lineup_id, player_id, is_starter, slot)
    select v_lineup, t.pid, false, t.ord::int
    from unnest(v_bench) with ordinality as t(pid, ord);

    select coalesce(sum(s.points), 0)
           + coalesce(sum(case when lp.player_id = v_cap then s.points else 0 end), 0)
    into v_base
    from app.lineup_players lp
    join app.player_gameweek_stats s on s.player_id = lp.player_id
    join app.fixtures f on f.id = s.fixture_id and f.gameweek_id = v_gw1
    where lp.lineup_id = v_lineup and lp.is_starter;

    insert into app.entry_gameweek_results
      (entry_id, gameweek_id, base_points, captain_player_id, chip_multiplier,
       bench_boost_used, transfer_hits, total_points, computed_at)
    values (v_entry, v_gw1, v_base, v_cap, 2, false, 0, v_base, now());

    update app.entries set total_points = v_base where id = v_entry;
    update app.lineups set computed_points = v_base, points_applied = true where id = v_lineup;

    if seq in (1, 2) then
      select sp.player_id, p."position"::text
      into v_out, v_pos
      from app.squad_players sp
      join app.players p on p.id = sp.player_id
      where sp.entry_id = v_entry
      order by sp.purchased_price desc
      limit 1;

      select p.id into v_in
      from app.players p
      where p."position"::text = v_pos
        and p.status = 'available'
        and not (p.id = any(v_chosen))
        and (select count(*)
               from app.squad_players sp
               join app.players q on q.id = sp.player_id
              where sp.entry_id = v_entry and q.team_id = p.team_id) < 3
      order by p.price asc
      limit 1;

      if v_in is not null then
        insert into app.transfers(entry_id, gameweek_id, player_in, player_out, points_hit)
        values (v_entry, v_gw2, v_in, v_out, 0);
      end if;
    end if;

    if seq = 2 then
      select sp.player_id, p."position"::text
      into v_out, v_pos
      from app.squad_players sp
      join app.players p on p.id = sp.player_id
      where sp.entry_id = v_entry
      order by sp.purchased_price desc
      offset 1 limit 1;

      select p.id into v_in
      from app.players p
      where p."position"::text = v_pos
        and p.status = 'available'
        and not (p.id = any(v_chosen))
        and (select count(*)
               from app.squad_players sp
               join app.players q on q.id = sp.player_id
              where sp.entry_id = v_entry and q.team_id = p.team_id) < 3
      order by p.price desc
      limit 1;

      if v_in is not null then
        insert into app.transfers(entry_id, gameweek_id, player_in, player_out, points_hit)
        values (v_entry, v_gw2, v_in, v_out, 2);
      end if;
    end if;
  end loop;
end $$;

select pr.username,
       (select count(*) from app.squad_players sp where sp.entry_id = e.id) as squad,
       (select count(*) from app.lineup_players lp
          join app.lineups l on l.id = lp.lineup_id
         where l.entry_id = e.id and l.gameweek_id = (select id from app.gameweeks where number = 1)
           and lp.is_starter) as gw1_starters,
       (select count(*) from app.lineup_players lp
          join app.lineups l on l.id = lp.lineup_id
         where l.entry_id = e.id and l.gameweek_id = (select id from app.gameweeks where number = 1)
           and not lp.is_starter) as gw1_bench,
       e.total_points
from app.entries e
join app.profiles pr on pr.id = e.user_id
order by pr.username;
