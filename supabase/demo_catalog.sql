-- =========================================================
-- KaMSA Fantasy — LOCAL player catalog (demo data)
-- =========================================================
-- The real roster lives only in the hosted project. This file
-- fabricates a league that matches what demo_seed.sql expects:
--   teams named 'دفعة 29' … 'دفعة 35' (referenced by the fixtures),
--   every team staffed 2 GK / 5 DEF / 5 MID / 3 FWD (15 players),
--   prices spread 3.0–9.5m so cheapest-15 stays well under £100m.
-- Idempotent: does nothing when players already exist.

do $$
declare
  v_teams text[] := array['29','30','31','32','33','34','35'];
  v_team text;
  v_code text;
  v_team_id uuid;
  gk  int := 0;
  dfn int := 0;
  mid int := 0;
  fwd int := 0;
  i   int;
  firstnames text[] := array['أحمد','محمد','عمر','يوسف','خالد','بلال','طارق','سيف','مرتضى','أنس',
                             'صديق','إيهاب','وليد','رامي','زياد','حسن','فارس','جمال','عادل','باسم'];
  lastnames  text[] := array['عثمان','حسن','إبراهيم','الطيب','ياسين','علي','صالح','فهد','نور','كمال',
                             'عبد الله','الشمسي','عيسى','مرجان','الزكي'];
  english    text[] := array['Ahmed','Mohammed','Omar','Youssef','Khaled','Bilal','Tariq','Saif','Murtada','Anas',
                             'Siddiq','Ehab','Walid','Rami','Ziyad','Hassan','Faris','Jamal','Adel','Bassam'];
begin
  if exists (select 1 from app.players) then
    raise notice 'players already present — catalog skipped';
    return;
  end if;

  foreach v_team in array v_teams loop
    v_code := 'B' || v_team;
    insert into app.real_teams(name, name_en, short_code)
    values ('دفعة ' || v_team, 'Batch ' || v_team, v_code)
    on conflict (name) do nothing
    returning id into v_team_id;

    gk := 0; dfn := 0; mid := 0; fwd := 0;

    -- 2 goalkeepers
    for i in 1..2 loop
      gk := gk + 1;
      insert into app.players(team_id, name, name_en, position, price, status)
      values (v_team_id,
              firstnames[(gk * 7 + v_team::int) % 20 + 1] || ' ' || lastnames[(gk * 3 + v_team::int) % 15 + 1],
              english[(gk * 7 + v_team::int) % 20 + 1] || ' GK' || v_team,
              'GK', round((3.5 + random() * 2)::numeric, 1), 'available');
    end loop;

    -- 5 defenders
    for i in 1..5 loop
      dfn := dfn + 1;
      insert into app.players(team_id, name, name_en, position, price, status)
      values (v_team_id,
              firstnames[(dfn * 5 + v_team::int) % 20 + 1] || ' ' || lastnames[(dfn * 11 + v_team::int) % 15 + 1],
              english[(dfn * 5 + v_team::int) % 20 + 1] || ' DF' || v_team,
              'DEF', round((3.5 + random() * 3)::numeric, 1), 'available');
    end loop;

    -- 5 midfielders
    for i in 1..5 loop
      mid := mid + 1;
      insert into app.players(team_id, name, name_en, position, price, status)
      values (v_team_id,
              firstnames[(mid * 13 + v_team::int) % 20 + 1] || ' ' || lastnames[(mid * 7 + v_team::int) % 15 + 1],
              english[(mid * 13 + v_team::int) % 20 + 1] || ' MF' || v_team,
              'MID', round((4.5 + random() * 3.5)::numeric, 1), 'available');
    end loop;

    -- 3 forwards
    for i in 1..3 loop
      fwd := fwd + 1;
      insert into app.players(team_id, name, name_en, position, price, status)
      values (v_team_id,
              firstnames[(fwd * 17 + v_team::int) % 20 + 1] || ' ' || lastnames[(fwd * 9 + v_team::int) % 15 + 1],
              english[(fwd * 17 + v_team::int) % 20 + 1] || ' FW' || v_team,
              'FWD', round((5.0 + random() * 4.5)::numeric, 1), 'available');
    end loop;
  end loop;

  raise notice 'catalog created: % teams, % players',
    (select count(*) from app.real_teams), (select count(*) from app.players);
end $$;
