-- pgTAP: the bulk price rise (0064) — admin-only, the 5–20% guard, the exact
-- maths, the 15.0m clamp, and the one price-change notification per manager.

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, app, auth;

select no_plan();

-- ---- fixtures --------------------------------------------------------------
insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data, aud, role) values
  ('b2000000-0000-0000-0000-0000000000ad', 'pc_admin@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"pc_admin","display_name":"Price Admin","batch":"29"}',
   'authenticated', 'authenticated'),
  ('b2000000-0000-0000-0000-0000000000c1', 'pc_manager@kamsa.test',
   '{"provider":"email","providers":["email"]}',
   '{"username":"pc_manager","display_name":"Price Manager","batch":"29"}',
   'authenticated', 'authenticated');

insert into public.uni_clubs (id, name, short_name)
values ('c2000000-0000-0000-0000-000000000001', 'Price FC', 'PFC');

insert into public.uni_players (id, club_id, name, position, price, is_active) values
  ('d2000000-0000-0000-0000-000000000001', 'c2000000-0000-0000-0000-000000000001',
   'Price Cheap', 'MID', 4.0, true),
  ('d2000000-0000-0000-0000-000000000002', 'c2000000-0000-0000-0000-000000000001',
   'Price Pricey', 'MID', 9.0, true),
  ('d2000000-0000-0000-0000-000000000003', 'c2000000-0000-0000-0000-000000000001',
   'Price Retired', 'MID', 5.0, false),
  ('d2000000-0000-0000-0000-000000000004', 'c2000000-0000-0000-0000-000000000001',
   'Price Ceiling', 'MID', 14.0, true);

insert into public.uni_squads (id, user_id, name)
values ('d2000000-0000-0000-0000-0000000000a1',
        'b2000000-0000-0000-0000-0000000000c1', 'Price Manager FC');

-- The admin fixture's profile is created by the auth trigger; promote it.
update app.profiles set role = 'admin'
 where id = 'b2000000-0000-0000-0000-0000000000ad';

-- ---- a plain manager is refused -------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"b2000000-0000-0000-0000-0000000000c1","role":"authenticated"}', true);
select throws_ok(
  $$ select public.uni_admin_apply_price_change(10) $$,
  'P0001', 'admin_only', 'price: a plain manager cannot raise prices');

-- ---- the admin guard rejects anything outside 5–20% ------------------------
reset role;
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"b2000000-0000-0000-0000-0000000000ad","role":"authenticated"}', true);

select throws_ok(
  $$ select public.uni_admin_apply_price_change(4) $$,
  'P0001', 'percent_out_of_range', 'price: 4% is below the range');
select throws_ok(
  $$ select public.uni_admin_apply_price_change(21) $$,
  'P0001', 'percent_out_of_range', 'price: 21% is above the range');

-- ---- a 10% rise: exact maths, the clamp and the record ---------------------
create temp table _pc as
  select public.uni_admin_apply_price_change(10) as affected;

select is((select affected from _pc),
  (select count(*)::int from public.uni_players where is_active),
  'price: reports every active player it raised');

select is((select price from public.uni_players
           where id = 'd2000000-0000-0000-0000-000000000001'),
  4.4::numeric, 'price: 4.0 rises 10% to 4.4');
select is((select price_change from public.uni_players
           where id = 'd2000000-0000-0000-0000-000000000001'),
  0.4::numeric, 'price: the rise is recorded as the delta');
select is((select price from public.uni_players
           where id = 'd2000000-0000-0000-0000-000000000002'),
  9.9::numeric, 'price: 9.0 rises 10% to 9.9');
select is((select price from public.uni_players
           where id = 'd2000000-0000-0000-0000-000000000003'),
  5.0::numeric, 'price: an inactive player is left alone');
select is((select price_change from public.uni_players
           where id = 'd2000000-0000-0000-0000-000000000003'),
  0.0::numeric, 'price: an inactive player keeps a zero delta');
select is((select price from public.uni_players
           where id = 'd2000000-0000-0000-0000-000000000004'),
  15.0::numeric, 'price: the rise is clamped at the 15.0 ceiling');
select is((select price_change from public.uni_players
           where id = 'd2000000-0000-0000-0000-000000000004'),
  1.0::numeric, 'price: the clamped delta is recorded');

-- ---- the manager is told, once ---------------------------------------------
reset role;
select is((select count(*)::int from public.uni_notifications
           where user_id = 'b2000000-0000-0000-0000-0000000000c1'
             and kind = 'price_change'),
  1, 'notify: the squad owner gets exactly one price-change message');
select is((select body from public.uni_notifications
           where user_id = 'b2000000-0000-0000-0000-0000000000c1'
             and kind = 'price_change'),
  'Player prices rose by 10%.', 'notify: the body carries the percentage');

-- ---- preferences cover the new kind ----------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"b2000000-0000-0000-0000-0000000000c1","role":"authenticated"}', true);
select is((public.uni_set_notification_pref('price_change', false)).price_change,
  false, 'pref: price changes can be muted');
select throws_ok(
  $$ select public.uni_set_notification_pref('bogus', true) $$,
  'P0001', 'bad_kind', 'pref: an unknown kind is still rejected');

select * from finish();
rollback;
