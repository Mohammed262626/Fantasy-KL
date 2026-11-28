-- pgTAP: scoring-rule drift, bridge views, leaderboard ranking, GW ranking, RLS.
--
-- `publish-gameweek` hardcodes the same scoring table as 0006, so this suite
-- acts as the canary for rule drift on the database side.

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

-- ---------------------------------------------------------------------------
-- scoring rules: exactly the 15 keys the engine implements
-- ---------------------------------------------------------------------------
select is((select count(*) from app.scoring_rules), 15::bigint, '15 scoring rules');
select is((select points from app.scoring_rules where key = 'gk_goal'), 6, 'GK goal = 6');
select is((select points from app.scoring_rules where key = 'def_goal'), 6, 'DEF goal = 6');
select is((select points from app.scoring_rules where key = 'mid_goal'), 5, 'MID goal = 5');
select is((select points from app.scoring_rules where key = 'fwd_goal'), 4, 'FWD goal = 4');
select is((select points from app.scoring_rules where key = 'clean_sheet_gk'), 4, 'GK clean sheet = 4');
select is((select points from app.scoring_rules where key = 'clean_sheet_def'), 4, 'DEF clean sheet = 4');
select is((select points from app.scoring_rules where key = 'clean_sheet_mid'), 1, 'MID clean sheet = 1');
select is((select points from app.scoring_rules where key = 'conceded_per2'), -1, 'conceded /2 = -1');
select is((select points from app.scoring_rules where key = 'saves_per3'), 1, 'saves /3 = +1');
select is((select points from app.scoring_rules where key = 'assist'), 3, 'assist = 3');
select is((select points from app.scoring_rules where key = 'motm'), 3, 'MOTM = 3');
select is((select points from app.scoring_rules where key = 'appearance'), 1, 'appearance = 1');
select is((select points from app.scoring_rules where key = 'yellow'), -2, 'yellow = -2');
select is((select points from app.scoring_rules where key = 'red'), -5, 'red = -5');
select is((select points from app.scoring_rules where key = 'own_goal'), 0, 'own goal = 0');

-- ---------------------------------------------------------------------------
-- bridge views exist
-- ---------------------------------------------------------------------------
select has_view('public', 'profiles', 'profiles view exists');
select has_view('public', 'real_teams', 'real_teams view exists');
select has_view('public', 'players', 'players view exists');
select has_view('public', 'gameweeks', 'gameweeks view exists');
select has_view('public', 'fixtures', 'fixtures view exists');
select has_view('public', 'entries', 'entries view exists');
select has_view('public', 'squad_players', 'squad_players view exists');
select has_view('public', 'lineups', 'lineups view exists');
select has_view('public', 'lineup_players', 'lineup_players view exists');
select has_view('public', 'transfers', 'transfers view exists');
select has_view('public', 'player_gameweek_stats', 'player_gameweek_stats view exists');
select has_view('public', 'entry_gameweek_results', 'entry_gameweek_results view exists');
select has_view('public', 'scoring_rules', 'scoring_rules view exists');
select has_view('public', 'leaderboard', 'leaderboard view exists');

-- ---------------------------------------------------------------------------
-- deterministic leaderboard + GW ranking
-- ---------------------------------------------------------------------------
delete from app.transfers;
delete from app.fixtures;
delete from app.lineups;
delete from app.entry_gameweek_results;
delete from app.gameweeks;
delete from app.entries;

insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, aud, role) values
  ('e1000000-0000-0000-0000-000000000001', 'pg_lb1@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"pg_lb1","display_name":"Leader","batch":"30"}',
   'authenticated', 'authenticated'),
  ('e1000000-0000-0000-0000-000000000002', 'pg_lb2@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"pg_lb2","display_name":"Chaser","batch":"31"}',
   'authenticated', 'authenticated');

insert into app.entries (id, user_id, name, total_points, free_transfers_bank) values
  ('e2000000-0000-0000-0000-000000000001', 'e1000000-0000-0000-0000-000000000001', 'Leader FC', 30, 1),
  ('e2000000-0000-0000-0000-000000000002', 'e1000000-0000-0000-0000-000000000002', 'Chaser FC', 10, 1);

insert into app.gameweeks (id, number, title, starts_at, deadline_at, is_published, published_at) values
  ('e3000000-0000-0000-0000-000000000001', 50, 'GW published', now() - interval '2 days',
   now() - interval '3 days', true, now() - interval '1 day');

insert into app.entry_gameweek_results
  (entry_id, gameweek_id, base_points, total_points, computed_at) values
  ('e2000000-0000-0000-0000-000000000001', 'e3000000-0000-0000-0000-000000000001', 40, 40, now()),
  ('e2000000-0000-0000-0000-000000000002', 'e3000000-0000-0000-0000-000000000001', 25, 25, now());

select set_config('request.jwt.claims',
  '{"sub":"e1000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
set local role authenticated;

select is((select count(*) from public.leaderboard), 2::bigint, 'leaderboard lists every entry');
select is((select overall_rank from public.leaderboard where team_name = 'Leader FC'),
  1::bigint, 'higher total is rank 1');
select is((select overall_rank from public.leaderboard where team_name = 'Chaser FC'),
  2::bigint, 'lower total is rank 2');
select is((select count(*) from app.get_gameweek_ranking('e3000000-0000-0000-0000-000000000001')),
  2::bigint, 'GW ranking returns both entries');
select is((select gw_points from app.get_gameweek_ranking('e3000000-0000-0000-0000-000000000001')
            where entry_id = 'e2000000-0000-0000-0000-000000000002'),
  25, 'GW ranking exposes the entry score');
select is((select gw_rank from app.get_gameweek_ranking('e3000000-0000-0000-0000-000000000001')
            where entry_id = 'e2000000-0000-0000-0000-000000000002'),
  2::bigint, 'GW rank follows total points');

select is((select count(*) from app.get_gameweek_ranking('e3000000-0000-0000-0000-000000000001')),
  2::bigint, 'GW ranking ignores the caller RLS for a global board');

select is((select count(*) from public.entries), 1::bigint, 'u1 reads own entry through the view');
select is((select count(*) from public.entry_gameweek_results), 2::bigint,
  'published GW results are readable');

select set_config('request.jwt.claims',
  '{"sub":"e1000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
set local role authenticated;

select is((select count(*) from public.entries), 1::bigint, 'u2 reads only its own entry');
select is((select count(*) from public.entries
            where user_id = 'e1000000-0000-0000-0000-000000000001'),
  0::bigint, 'u2 cannot read u1 entry through the view');
select is((select count(*) from public.leaderboard), 2::bigint,
  'leaderboard stays global for every signed-in user');

select * from finish();
rollback;