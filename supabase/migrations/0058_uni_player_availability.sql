-- =========================================================
-- 0058 — Player availability: doubtful / injured / suspended / unavailable
-- =========================================================
-- Phase 2 of the admin refactor. 0048 introduced a two-state availability
-- (`available` / `doubtful` / `unavailable`) plus free-text `news`. Managers
-- need the fuller picture the brief asks for:
--
--   * four problem states + a server-side hint about when the player is back
--   * a short reason next to the badge wherever the player appears
--   * a "red card suggests a ban" nudge (enforced in the app, never blocking)
--
-- So we widen the `status` domain, add `status_note` (the reason) and
-- `return_gameweek` (the gameweek number the player is expected back for),
-- and share the badge code / ordering through two tiny immutable helpers.

alter table public.uni_players
  add column if not exists status_note text,
  add column if not exists return_gameweek int;

alter table public.uni_players
  drop constraint if exists uni_players_status_check;
alter table public.uni_players
  add constraint uni_players_status_check
  check (status in ('available', 'doubtful', 'injured', 'suspended', 'unavailable'));

alter table public.uni_players
  drop constraint if exists uni_players_return_gw_check;
alter table public.uni_players
  add constraint uni_players_return_gw_check
  check (return_gameweek is null or return_gameweek > 0);

-- ---------------------------------------------------------------------------
-- 1. Shared status helpers (one mapping for badges, ordering and the app).
-- ---------------------------------------------------------------------------
-- Short code shown on the shirt badge: S / I / D / OUT / OK.
create or replace function public.uni_player_status_code(p_status text)
returns text
language sql
immutable
as $$
  select case p_status
    when 'suspended'   then 'S'
    when 'injured'     then 'I'
    when 'doubtful'    then 'D'
    when 'unavailable' then 'OUT'
    else 'OK' end;
$$;

-- Severity order (worst first) for lists such as the injury-news feed.
create or replace function public.uni_player_status_rank(p_status text)
returns int
language sql
immutable
as $$
  select case p_status
    when 'suspended'   then 0
    when 'injured'     then 1
    when 'unavailable' then 2
    when 'doubtful'    then 3
    else 4 end;
$$;

-- ---------------------------------------------------------------------------
-- 2. Injury news now carries the reason and the return gameweek as well.
-- ---------------------------------------------------------------------------
drop function if exists public.uni_injury_news(int);
create or replace function public.uni_injury_news(p_limit int default 10)
returns table(
  player_id uuid,
  player_name text,
  pos text,
  club_id uuid,
  club_short text,
  status text,
  news text,
  status_note text,
  return_gameweek int
)
language sql
stable
security definer
set search_path = public, auth
as $$
  select p.id, p.name, p.position, p.club_id, c.short_name,
         p.status, p.news, p.status_note, p.return_gameweek
  from public.uni_players p
  join public.uni_clubs c on c.id = p.club_id
  where p.is_active
    and (p.status <> 'available'
         or (p.news is not null and btrim(p.news) <> '')
         or (p.status_note is not null and btrim(p.status_note) <> ''))
  order by public.uni_player_status_rank(p.status), p.name
  limit greatest(coalesce(p_limit, 10), 0);
$$;

-- ---------------------------------------------------------------------------
-- grants: authenticated only (the app is always signed in).
-- ---------------------------------------------------------------------------
do $$
declare
  f text;
begin
  foreach f in array array[
    'uni_player_status_code(text)',
    'uni_player_status_rank(text)',
    'uni_injury_news(int)'
  ]
  loop
    execute format('revoke all on function public.%s from public', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end;
$$;

notify pgrst, 'reload schema';
