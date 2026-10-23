-- KaMSA Fantasy — DEMO SEED (safe, clearly labelled test data)
-- Run top-to-bottom once. Everything created here is removed by demo_purge.sql.
-- Creates: 5 demo profiles + your MOMO entry, GW1 (played/published), GW2 (open),
-- fixtures (incl. one postponed), valid 15-player squads (2 GK / 5 DEF / 5 MID / 3 FWD,
-- <=3 per real team, <=£100m) with 11+4 lineups, GW1 stats, computed GW1 results,
-- and a few GW2 same-position transfers (one with a -2 hit).

-- ---------- 0. cleanup (idempotent) ----------
delete from app.transfers
 where entry_id in (select id from app.entries where name like 'فريق تجريبي%');
delete from app.gameweeks where title like '%تجريبية%';
delete from app.entries where name like 'فريق تجريبي%';
delete from auth.users where email like 'demo_%@kamsa.test';

-- ---------- 1. demo auth users (trigger creates profiles) ----------
do $$
declare i int;
begin
  for i in 1..5 loop
    insert into auth.users
      (id, email, raw_app_meta_data, raw_user_meta_data, aud, role,
       email_confirmed_at, created_at, updated_at)
    values
      (gen_random_uuid(),
       'demo_' || i || '@kamsa.test',
       '{"provider":"email","providers":["email"]}'::jsonb,
       jsonb_build_object(
         'username', 'demo_' || i,
         'display_name', 'د. اختبار ' || i,
         'batch', (28 + i)::text
       ),
       'authenticated', 'authenticated', now(), now(), now());
  end loop;
end $$;

-- ---------- 2. full seed ----------
do $$
declare
  v_gw1 uuid;
  v_gw2 uuid;
  v_users uuid[];
  v_uid uuid;
  v_entry uuid;
  v_lineup uuid;
  v_base int;
  v_positions text[] := array['GK', 'DEF', 'MID', 'FWD'];
  v_needed int[] := array[2, 5, 5, 3];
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
  i int;
  pi int;
  n int;
begin
  -- gameweeks
  insert into app.gameweeks(number, title, starts_at, deadline_at, is_published, published_at)
  values (1, 'الجولة الأولى — تجريبية', now() - interval '10 days', now() - interval '11 days',
          true, now() - interval '9 days')
  returning id into v_gw1;

  insert into app.gameweeks(number, title, starts_at, deadline_at, is_published)
  values (2, 'الجولة الثانية — تجريبية', now() + interval '3 days', now() + interval '2 days', false)
  returning id into v_gw2;

  -- GW1 fixtures (played)
  insert into app.fixtures(gameweek_id, home_team_id, away_team_id, kickoff_at, venue,
                           home_goals, away_goals, status)
  select v_gw1, h.id, a.id, now() - interval '10 days' + interval '2 hours',
         'ملعب جامعة كسلا', 3, 1, 'played'
  from app.real_teams h, app.real_teams a
  where h.name = 'دفعة 29' and a.name = 'دفعة 30';

  insert into app.fixtures(gameweek_id, home_team_id, away_team_id, kickoff_at, venue,
                           home_goals, away_goals, status)
  select v_gw1, h.id, a.id, now() - interval '10 days' + interval '3 hours',
         'الصالة المغطاة', 2, 2, 'played'
  from app.real_teams h, app.real_teams a
  where h.name = 'دفعة 31' and a.name = 'دفعة 32';

  insert into app.fixtures(gameweek_id, home_team_id, away_team_id, kickoff_at, venue,
                           home_goals, away_goals, status)
  select v_gw1, h.id, a.id, now() - interval '10 days' + interval '4 hours',
         'ملعب جامعة كسلا', 0, 2, 'played'
  from app.real_teams h, app.real_teams a
  where h.name = 'دفعة 33' and a.name = 'دفعة 34';

  -- GW2 fixtures (scheduled + one postponed)
  insert into app.fixtures(gameweek_id, home_team_id, away_team_id, kickoff_at, venue, status)
  select v_gw2, h.id, a.id, now() + interval '3 days', 'ملعب جامعة كسلا', 'scheduled'
  from app.real_teams h, app.real_teams a
  where h.name = 'دفعة 29' and a.name = 'دفعة 31';

  insert into app.fixtures(gameweek_id, home_team_id, away_team_id, kickoff_at, venue, status)
  select v_gw2, h.id, a.id, now() + interval '3 days' + interval '2 hours', 'الصالة المغطاة', 'scheduled'
  from app.real_teams h, app.real_teams a
  where h.name = 'دفعة 32' and a.name = 'دفعة 34';

  insert into app.fixtures(gameweek_id, home_team_id, away_team_id, kickoff_at, original_kickoff_at, venue, status)
  select v_gw2, h.id, a.id, now() + interval '3 days' + interval '3 hours',
         now() + interval '3 days' + interval '3 hours', 'ملعب جامعة كسلا', 'postponed'
  from app.real_teams h, app.real_teams a
  where h.name = 'دفعة 35' and a.name = 'دفعة 30';

  -- GW1 player stats (position-aware points; per team the top 6 by price play,
  -- the cheapest 7th gets a yellow card, the priciest is MOTM).
  insert into app.player_gameweek_stats
    (fixture_id, player_id, played, was_starter, goals, own_goals, assists,
     saves, conceded, yellow_cards, red_cards, motm, points)
  with fx as (
    select f.id, f.home_team_id, f.away_team_id, f.home_goals, f.away_goals
    from app.fixtures f
    where f.gameweek_id = v_gw1
  ),
  j as (
    select p.id as player_id, p.team_id, p."position"::text as pos, f.id as fid,
           case when f.home_team_id = p.team_id then f.away_goals else f.home_goals end as conceded,
           row_number() over (partition by p.team_id order by p.price desc, p.id) as rn
    from app.players p
    join fx f on p.team_id in (f.home_team_id, f.away_team_id)
  ),
  x as (
    select j.*,
      (j.rn <= 6) as played,
      case when j.pos in ('FWD', 'MID') then case j.rn when 1 then 2 when 2 then 1 else 0 end
           else 0 end as goals,
      case when j.pos in ('MID', 'DEF') then case j.rn when 3 then 1 when 5 then 1 else 0 end
           else 0 end as assists,
      case when j.pos = 'GK' and j.rn = 1 then 5 else 0 end as saves,
      case when j.rn = 7 then 1 else 0 end as yellow,
      (j.rn = 1) as motm
    from j
  )
  select fid, player_id, played, played, goals, 0, assists, saves, conceded, yellow, 0, motm,
         (case when played then 1 else 0 end)
         + goals * (case when pos in ('GK', 'DEF') then 6 when pos = 'MID' then 5 else 4 end)
         + assists * 3
         + (case when played and conceded = 0 and pos in ('GK', 'DEF') then 4
                 when played and conceded = 0 and pos = 'MID' then 1
                 else 0 end)
         + (case when pos = 'GK' then floor(saves / 3.0)::int else 0 end)
         - (case when pos in ('GK', 'DEF') then floor(conceded / 2.0)::int else 0 end)
         - yellow * 2
         + (case when motm then 3 else 0 end)
  from x;

  -- squads: MOMO first, then the 5 demo managers
  select array_agg(id order by case when username = 'MOMO' then 0 else 1 end, username)
  into v_users
  from app.profiles
  where username = 'MOMO' or username like 'demo_%';

  if v_users is null then
    raise exception 'no profiles found (expected MOMO)';
  end if;

  for i in 0..(array_length(v_users, 1) - 1) loop
    v_uid := v_users[i + 1];

    insert into app.entries(user_id, name, joined_gw, free_transfers_bank, total_points)
    values (v_uid, 'فريق تجريبي ' || (i + 1), 1, 1, 0)
    returning id into v_entry;

    -- 15-man squad: cheapest legal pick per slot (2 GK / 5 DEF / 5 MID / 3 FWD),
    -- never more than 3 players from one real team.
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

    -- starters: 4-4-2 (1 GK, 4 DEF, 4 MID, 2 FWD); bench = the remaining 4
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
    where (pos = 'GK' and rn = 1) or (pos = 'DEF' and rn <= 4)
       or (pos = 'MID' and rn <= 4) or (pos = 'FWD' and rn <= 2);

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
    into v_bench
    from ranked
    where not ((pos = 'GK' and rn = 1) or (pos = 'DEF' and rn <= 4)
            or (pos = 'MID' and rn <= 4) or (pos = 'FWD' and rn <= 2));

    -- captain = most expensive starter, vice = next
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

    -- GW1 result: starter points + captain bonus (no hits)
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

    -- pending-window transfers (same position, <=3 per team) so hits are visible
    if i in (1, 2) then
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

    if i = 2 then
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
