-- =========================================================
-- 0021 — University app: atomic first-time squad creation
-- =========================================================
-- One RPC writes the squad + all 15 squad_players in a single transaction.
-- Mirrors the rules enforced in the UI:
--   15 players · 2 GK / 5 DEF / 5 MID / 3 FWD · max 3 per club · <= 100.0m
--   11 starters in a legal 4-4-2 · 4 bench slots ordered 1..4
-- Captain / vice are deliberately NOT set here: squad selection forbids them.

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

  -- max 3 from any one club
  if exists (
    select 1 from public.uni_players
    where id = any(p_all)
    group by club_id
    having count(*) > 3
  ) then
    raise exception 'max_3_per_club';
  end if;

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
    (squad_id, player_id, is_starter, is_captain, is_vice, sub_order, purchase_price)
  select v_squad_id, p.id, true, false, false, null, p.price
  from unnest(p_starters) as s(id)
  join public.uni_players p on p.id = s.id;

  insert into public.uni_squad_players
    (squad_id, player_id, is_starter, is_captain, is_vice, sub_order, purchase_price)
  select v_squad_id, p.id, false, false, false, b.ord::int, p.price
  from unnest(p_bench) with ordinality as b(id, ord)
  join public.uni_players p on p.id = b.id;

  return v_squad_id;
end;
$$;

revoke all on function public.uni_create_squad(text, uuid[], uuid[], uuid[]) from public;
grant execute on function public.uni_create_squad(text, uuid[], uuid[], uuid[]) to authenticated;