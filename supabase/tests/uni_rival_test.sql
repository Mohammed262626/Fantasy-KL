-- pgTAP: rival view — a squad's frozen lineup stays hidden until the
-- gameweek deadline, both through the RPC and the table policy (0045).

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

-- ---- fixtures --------------------------------------------------------------
insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, aud, role) values
  ('e0000000-0000-0000-0000-000000000001', 'uni_manager_a@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"uni_manager_a","display_name":"Manager A","batch":"29"}',
   'authenticated', 'authenticated'),
  ('e0000000-0000-0000-0000-000000000002', 'uni_manager_b@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"uni_manager_b","display_name":"Manager B","batch":"29"}',
   'authenticated', 'authenticated');

insert into public.uni_clubs (id, name, short_name) values
  ('c0000000-0000-0000-0000-00000000000a'::uuid, 'Batch A', 'A');

-- One club, four players; a fresh gameweek already locked and one still open.
insert into public.uni_players (club_id, name, position, price)
select 'c0000000-0000-0000-0000-00000000000a'::uuid,
       'Z' || lpad(g::text, 2, '0'),
       case when g = 1 then 'GK' else 'MID' end,
       5.0
from generate_series(1, 4) g;

insert into public.uni_gameweeks (id, number, deadline) values
  ('90000000-0000-0000-0000-000000000901', 901, now() - interval '1 day'),
  ('90000000-0000-0000-0000-000000000902', 902, now() + interval '1 day');

insert into public.uni_squads (id, user_id, name) values
  ('d0000000-0000-0000-0000-00000000000a',
   'e0000000-0000-0000-0000-000000000001', 'Manager A FC'),
  ('d0000000-0000-0000-0000-00000000000b',
   'e0000000-0000-0000-0000-000000000002', 'Manager B FC');

-- Manager A has a frozen lineup for both gameweeks; Manager B only for the
-- still-open one (their own private window).
insert into public.uni_squad_picks
  (gameweek_id, squad_id, player_id, is_starter, is_captain, is_vice,
   slot, sub_order, purchase_price)
select gw, squad, p.id, p.name <> 'Z04', p.name = 'Z02', false,
       right(p.name, 2)::smallint, null, 5.0
from public.uni_players p,
     (values
        ('90000000-0000-0000-0000-000000000901'::uuid,
         'd0000000-0000-0000-0000-00000000000a'::uuid),
        ('90000000-0000-0000-0000-000000000902'::uuid,
         'd0000000-0000-0000-0000-00000000000a'::uuid),
        ('90000000-0000-0000-0000-000000000902'::uuid,
         'd0000000-0000-0000-0000-00000000000b'::uuid)) g(gw, squad)
where p.club_id = 'c0000000-0000-0000-0000-00000000000a';

-- ---- RPC: hidden until the deadline ----------------------------------------
-- Manager A: sees the locked week, not their own open one.
select set_config('request.jwt.claims',
  '{"sub":"e0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
set local role authenticated;

select is((select count(*)::int from public.uni_squad_lineup(
            'd0000000-0000-0000-0000-00000000000a',
            '90000000-0000-0000-0000-000000000901')),
  4, 'a locked gameweek exposes the full lineup');

select is((select count(*)::int from public.uni_squad_lineup(
            'd0000000-0000-0000-0000-00000000000a',
            '90000000-0000-0000-0000-000000000902')),
  0, 'an open gameweek exposes nothing, even to its own manager');

-- Manager B: may browse A's locked lineup, but not A's open one.
select set_config('request.jwt.claims',
  '{"sub":"e0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);

select is((select count(*)::int from public.uni_squad_lineup(
            'd0000000-0000-0000-0000-00000000000a',
            '90000000-0000-0000-0000-000000000901')),
  4, 'a rival may browse a locked lineup');

select is((select count(*)::int from public.uni_squad_lineup(
            'd0000000-0000-0000-0000-00000000000a',
            '90000000-0000-0000-0000-000000000902')),
  0, 'a rival sees nothing for an open gameweek');

-- ---- table policy: same rule without the RPC --------------------------------
select is((select count(*)::int from public.uni_squad_picks
            where squad_id = 'd0000000-0000-0000-0000-00000000000a'
              and gameweek_id = '90000000-0000-0000-0000-000000000901'),
  4, 'a locked lineup is readable straight from the table');

select is((select count(*)::int from public.uni_squad_picks
            where squad_id = 'd0000000-0000-0000-0000-00000000000a'
              and gameweek_id = '90000000-0000-0000-0000-000000000902'),
  0, 'an open rival lineup is hidden by row level security');

select is((select count(*)::int from public.uni_squad_picks
            where squad_id = 'd0000000-0000-0000-0000-00000000000b'
              and gameweek_id = '90000000-0000-0000-0000-000000000902'),
  4, 'a manager always sees their own open lineup');

select * from finish();
rollback;
