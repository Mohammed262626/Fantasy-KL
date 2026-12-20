-- =========================================================
-- 0069 — University app: final-round club limit + "what's new"
-- =========================================================
-- A normal gameweek still allows at most 4 players from one club. In the
-- final, only two clubs remain, so 4+4 is not enough to field a legal XI.
-- The server therefore raises the cap to 6 *for the two finalist clubs only*
-- when the current gameweek contains exactly two clubs. Every other club
-- keeps the normal 4-player cap, and the semi-finals (four clubs) are
-- unaffected.
--
-- The limit is enforced inside squad creation and transfers, and exposed to
-- the app through uni_club_limits() so the picker never offers an illegal
-- player and can show the right message.
--
-- The same migration adds server-owned release notes: the app asks
-- uni_whats_new(version, language) and shows the returned list once after an
-- update. Content can change without shipping another build.

-- ---------------------------------------------------------------------------
-- 1. helpers: which clubs are in the final?
-- ---------------------------------------------------------------------------
-- Exactly two distinct clubs in one gameweek means a final. Any other shape
-- (league round, semi-finals with four clubs, empty gameweek) returns an empty
-- array, so the normal 4-player cap applies.
create or replace function public.uni_final_club_ids(p_gw uuid)
returns uuid[]
language sql
stable
security definer
set search_path = public
as $$
  with clubs as (
    select home_club_id as club_id
    from public.uni_fixtures
    where gameweek_id = p_gw
    union
    select away_club_id
    from public.uni_fixtures
    where gameweek_id = p_gw
  )
  select case
    when count(*) = 2 then array_agg(club_id)
    else '{}'::uuid[]
  end
  from clubs;
$$;

revoke all on function public.uni_final_club_ids(uuid) from public;
grant execute on function public.uni_final_club_ids(uuid) to authenticated;

-- Per-club cap for one gameweek. Finalists get 6, everyone else 4.
create or replace function public.uni_club_limit_for_gw(p_gw uuid, p_club uuid)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select case
    when p_club = any(coalesce(public.uni_final_club_ids(p_gw), '{}'::uuid[]))
      then 6
    else 4
  end;
$$;

revoke all on function public.uni_club_limit_for_gw(uuid, uuid) from public;
grant execute on function public.uni_club_limit_for_gw(uuid, uuid) to authenticated;

-- What the app reads: the current cap for every club. The picker maps this
-- by club_id; a missing club falls back to 4.
create or replace function public.uni_club_limits()
returns table (club_id uuid, max_players integer)
language sql
stable
security definer
set search_path = public
as $$
  with current_gw as (
    select id from public.uni_gameweeks where is_current limit 1
  ),
  final_clubs as (
    select unnest(
      coalesce(public.uni_final_club_ids((select id from current_gw)), '{}'::uuid[])
    ) as club_id
  )
  select c.id as club_id,
         case when fc.club_id is null then 4 else 6 end as max_players
  from public.uni_clubs c
  left join final_clubs fc on fc.club_id = c.id
  order by c.short_name;
$$;

revoke all on function public.uni_club_limits() from public;
grant execute on function public.uni_club_limits() to authenticated;

-- ---------------------------------------------------------------------------
-- 2. squad creation uses the same cap
-- ---------------------------------------------------------------------------
create or replace function public.uni_create_squad(
  p_name text,
  p_all uuid[],
  p_starters uuid[],
  p_bench uuid[]
) returns uuid
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_uid uuid := auth.uid();
  v_squad_id uuid;
  v_spent numeric(6,1);
  v_count int;
  v_gw uuid;
  v_final uuid[];
  v_over4 boolean;
  v_over6 boolean;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if exists (select 1 from public.uni_squads where user_id = v_uid) then
    raise exception 'squad_exists';
  end if;

  -- shape
  if p_all is null or array_length(p_all, 1) is distinct from 15 then
    raise exception 'squad_size';
  end if;
  if (select count(distinct x) from unnest(p_all) x) is distinct from 15 then
    raise exception 'duplicate_player';
  end if;
  if p_starters is null or array_length(p_starters, 1) is distinct from 11 then
    raise exception 'starters_size';
  end if;
  if p_bench is null or array_length(p_bench, 1) is distinct from 4 then
    raise exception 'bench_size';
  end if;
  if (select count(distinct x) from unnest(p_starters) x) is distinct from 11
     or (select count(distinct x) from unnest(p_bench) x) is distinct from 4 then
    raise exception 'duplicate_player';
  end if;
  if not (p_starters <@ p_all) or not (p_bench <@ p_all) then
    raise exception 'player_not_in_squad';
  end if;
  if p_starters && p_bench then
    raise exception 'player_in_both';
  end if;

  -- every player must exist and be selectable
  select count(*) into v_count
  from public.uni_players
  where id = any(p_all) and is_active;
  if v_count is distinct from 15 then
    raise exception 'invalid_player';
  end if;

  -- position quotas
  if (select count(*) from public.uni_players
      where id = any(p_all) and position = 'GK') is distinct from 2 then
    raise exception 'quota_gk';
  end if;
  if (select count(*) from public.uni_players
      where id = any(p_all) and position = 'DEF') is distinct from 5 then
    raise exception 'quota_def';
  end if;
  if (select count(*) from public.uni_players
      where id = any(p_all) and position = 'MID') is distinct from 5 then
    raise exception 'quota_mid';
  end if;
  if (select count(*) from public.uni_players
      where id = any(p_all) and position = 'FWD') is distinct from 3 then
    raise exception 'quota_fwd';
  end if;

  -- 4 per club normally; 6 for the two finalists only in the final round.
  select id into v_gw from public.uni_gameweeks where is_current limit 1;
  v_final := coalesce(public.uni_final_club_ids(v_gw), '{}'::uuid[]);
  select
    coalesce(bool_or(cnt > 4 and not (club_id = any(v_final))), false),
    coalesce(bool_or(cnt > 6 and club_id = any(v_final)), false)
  into v_over4, v_over6
  from (
    select p.club_id, count(*) as cnt
    from public.uni_players p
    where p.id = any(p_all)
    group by p.club_id
  ) x;
  if v_over6 then raise exception 'max_6_per_club'; end if;
  if v_over4 then raise exception 'max_4_per_club'; end if;

  -- starters must form 1-4-4-2
  if (select count(*) from public.uni_players
      where id = any(p_starters) and position = 'GK') is distinct from 1
     or (select count(*) from public.uni_players
      where id = any(p_starters) and position = 'DEF') is distinct from 4
     or (select count(*) from public.uni_players
      where id = any(p_starters) and position = 'MID') is distinct from 4
     or (select count(*) from public.uni_players
      where id = any(p_starters) and position = 'FWD') is distinct from 2 then
    raise exception 'invalid_formation';
  end if;

  -- bench = one of each position
  if (select count(*) from public.uni_players
      where id = any(p_bench) and position = 'GK') is distinct from 1
     or (select count(*) from public.uni_players
      where id = any(p_bench) and position = 'DEF') is distinct from 1
     or (select count(*) from public.uni_players
      where id = any(p_bench) and position = 'MID') is distinct from 1
     or (select count(*) from public.uni_players
      where id = any(p_bench) and position = 'FWD') is distinct from 1 then
    raise exception 'invalid_bench';
  end if;

  -- budget
  select coalesce(sum(price), 0) into v_spent
  from public.uni_players
  where id = any(p_all);
  if v_spent > 100.0 + 0.001 then
    raise exception 'over_budget';
  end if;

  insert into public.uni_squads (user_id, name, bank, free_transfers)
  values (
    v_uid,
    coalesce(nullif(btrim(p_name), ''), 'My Club'),
    100.0 - v_spent,
    1
  )
  returning id into v_squad_id;

  insert into public.uni_squad_players
    (squad_id, player_id, is_starter, is_captain, is_vice, sub_order,
     purchase_price, slot)
  select v_squad_id, p.id, true, false, false, null, p.price, s.ord::int
  from unnest(p_starters) with ordinality as s(id, ord)
  join public.uni_players p on p.id = s.id;

  insert into public.uni_squad_players
    (squad_id, player_id, is_starter, is_captain, is_vice, sub_order,
     purchase_price, slot)
  select v_squad_id, p.id, false, false, false, b.ord::int, p.price,
         b.ord::int + 11
  from unnest(p_bench) with ordinality as b(id, ord)
  join public.uni_players p on p.id = b.id;

  return v_squad_id;
end;
$$;

revoke all on function public.uni_create_squad(text, uuid[], uuid[], uuid[]) from public;
grant execute on function public.uni_create_squad(text, uuid[], uuid[], uuid[]) to authenticated;

-- ---------------------------------------------------------------------------
-- 3. transfers use the same cap
-- ---------------------------------------------------------------------------
create or replace function public.uni_apply_transfers(
  p_out uuid[],
  p_in uuid[]
) returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_squad uuid;
  v_gw uuid;
  v_final uuid[];
  v_n int;
  v_free int;
  v_free_before int;
  v_extra int;
  v_out_value numeric(6,1);
  v_in_value numeric(6,1);
  v_bank numeric(6,1);
  v_over4 boolean;
  v_over6 boolean;
begin
  perform public.uni_assert_editable();
  v_squad := public.uni_current_squad();
  if v_squad is null then raise exception 'no_squad'; end if;

  if p_out is null or p_in is null
     or array_length(p_out, 1) is distinct from array_length(p_in, 1)
     or coalesce(array_length(p_out, 1), 0) = 0 then
    raise exception 'transfer_shape';
  end if;
  v_n := array_length(p_out, 1);
  if (select count(distinct x) from unnest(p_out) x) is distinct from v_n
     or (select count(distinct x) from unnest(p_in) x) is distinct from v_n then
    raise exception 'duplicate_player';
  end if;

  if (select count(*) from public.uni_squad_players
      where squad_id = v_squad and player_id = any(p_out)) is distinct from v_n then
    raise exception 'invalid_player_out';
  end if;
  if (select count(*) from public.uni_players
      where id = any(p_in) and is_active) is distinct from v_n then
    raise exception 'invalid_player_in';
  end if;
  if exists (
    select 1 from public.uni_squad_players
    where squad_id = v_squad and player_id = any(p_in)
  ) then
    raise exception 'player_already_owned';
  end if;

  if exists (
    select 1
    from unnest(p_out) with ordinality as o(id, ord)
    join unnest(p_in) with ordinality as i(id, ord) using (ord)
    join public.uni_players po on po.id = o.id
    join public.uni_players pi on pi.id = i.id
    where po.position <> pi.position
  ) then
    raise exception 'position_mismatch';
  end if;

  select id into v_gw from public.uni_gameweeks where is_current limit 1;
  v_final := coalesce(public.uni_final_club_ids(v_gw), '{}'::uuid[]);

  select
    coalesce(bool_or(cnt > 4 and not (club_id = any(v_final))), false),
    coalesce(bool_or(cnt > 6 and club_id = any(v_final)), false)
  into v_over4, v_over6
  from (
    select p.club_id, count(*) as cnt
    from public.uni_players p
    where p.id in (
      select player_id from public.uni_squad_players
      where squad_id = v_squad and not (player_id = any(p_out))
      union all
      select unnest(p_in)
    )
    group by p.club_id
  ) x;
  if v_over6 then raise exception 'max_6_per_club'; end if;
  if v_over4 then raise exception 'max_4_per_club'; end if;

  select coalesce(sum(sp.purchase_price), 0) into v_out_value
  from public.uni_squad_players sp
  where sp.squad_id = v_squad and sp.player_id = any(p_out);
  select coalesce(sum(p.price), 0) into v_in_value
  from public.uni_players p
  where p.id = any(p_in);

  select bank, free_transfers into v_bank, v_free_before
  from public.uni_squads where id = v_squad;
  v_bank := v_bank - (v_in_value - v_out_value);
  if v_bank < 0 then raise exception 'over_budget'; end if;

  v_extra := greatest(0, v_n - v_free_before);
  v_free := greatest(0, v_free_before - v_n);

  -- Log the deal first: this reads the outgoing purchase_price, which the
  -- UPDATE below overwrites on the same row.
  insert into public.uni_transfers
    (squad_id, gameweek_id, player_out_id, player_in_id,
     price_out, price_in, points_hit)
  select
    v_squad, v_gw, o.id, i.id, po.purchase_price, pi.price,
    case when o.ord <= v_free_before then 0 else 4 end
  from unnest(p_out) with ordinality as o(id, ord)
  join unnest(p_in) with ordinality as i(id, ord) using (ord)
  join public.uni_squad_players po
    on po.squad_id = v_squad and po.player_id = o.id
  join public.uni_players pi on pi.id = i.id;

  -- Incoming player takes over the outgoing player's row: same slot, sub_order,
  -- starter flag and armband. Updating in place keeps every unique constraint
  -- satisfied — no duplicate sub_order, still exactly one captain/vice.
  update public.uni_squad_players sp
  set player_id = i.id,
      purchase_price = pi.price
  from unnest(p_out) with ordinality as o(id, ord)
  join unnest(p_in) with ordinality as i(id, ord) using (ord)
  join public.uni_players pi on pi.id = i.id
  where sp.squad_id = v_squad and sp.player_id = o.id;

  update public.uni_squads
  set bank = v_bank,
      free_transfers = v_free
  where id = v_squad;
end;
$$;

revoke all on function public.uni_apply_transfers(uuid[], uuid[]) from public;
grant execute on function public.uni_apply_transfers(uuid[], uuid[]) to authenticated;

-- ---------------------------------------------------------------------------
-- 4. server-owned release notes
-- ---------------------------------------------------------------------------
create table if not exists public.uni_release_notes (
  version    text primary key,
  title_ar   text not null,
  title_en   text not null,
  items_ar   jsonb not null default '[]'::jsonb,
  items_en   jsonb not null default '[]'::jsonb,
  published  boolean not null default true,
  created_at timestamptz not null default now()
);

alter table public.uni_release_notes enable row level security;
revoke all on table public.uni_release_notes from public;

-- The app asks for its own installed version and language. The function
-- returns one JSON object (or null when that version has no notes), so the
-- app needs no extra table access.
create or replace function public.uni_whats_new(
  p_version text,
  p_lang text default 'ar'
) returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'version', version,
    'title', case
      when lower(coalesce(p_lang, 'ar')) like 'en%' then title_en
      else title_ar
    end,
    'items', case
      when lower(coalesce(p_lang, 'ar')) like 'en%' then items_en
      else items_ar
    end
  )
  from public.uni_release_notes
  where version = btrim(coalesce(p_version, ''))
    and published
  limit 1;
$$;

revoke all on function public.uni_whats_new(text, text) from public;
grant execute on function public.uni_whats_new(text, text) to authenticated;

-- First release that ships the server-driven notes. Keep the wording simple:
-- a normal manager should understand every line without football-admin terms.
insert into public.uni_release_notes
  (version, title_ar, title_en, items_ar, items_en)
values (
  '2.7.0',
  'ما الجديد في هذا التحديث',
  'What''s new in this update',
  '[
    "مباريات نصف النهائي: 33 ضد 31، و30 ضد 34",
    "في الدور النهائي يمكنك اختيار حتى 6 لاعبين من كل نادٍ من الفريقين المتأهلين",
    "تنبيه أوضح عند توفّر تحديث جديد للتطبيق",
    "تحسينات في السرعة والاستقرار"
  ]'::jsonb,
  '[
    "Semi-finals: B33 vs B31 and B30 vs B34",
    "In the final round you can pick up to 6 players from each of the two finalist clubs",
    "A clearer alert when a new app update is available",
    "Speed and stability improvements"
  ]'::jsonb
)
on conflict (version) do update
set title_ar = excluded.title_ar,
    title_en = excluded.title_en,
    items_ar = excluded.items_ar,
    items_en = excluded.items_en,
    published = true;
