-- =========================================================
-- 0035 — Batch 31 (الدفعة 31)
-- =========================================================
-- Adds the Batch 31 club and its 20 players. Purely additive: existing clubs,
-- players, squads, results, transfers and fixtures are untouched.
--
-- Positions follow the supplied list; the six wingers (جناح) are treated as
-- midfielders (MID), the same convention FPL uses for wide players.
--
-- Prices are derived per position exactly like migration 0030:
--   GK 4.0–4.5 · DEF 4.5–6.0 · MID 5.0–7.0 · FWD 6.0–10.0

insert into public.uni_clubs (name, short_name, color)
values ('Batch 31', 'B31', '#2F6F94')
on conflict (short_name) do nothing;

with src(batch, seq, name, position) as (
  values
    ('31', 1, 'يوسف إبراهيم',           'GK'),
    ('31', 2, 'محمد معتصم',             'GK'),
    ('31', 3, 'موسى علي موسى',          'DEF'),
    ('31', 4, 'مهنا محمد معلا',         'DEF'),
    ('31', 5, 'محمد عبد المنعم',        'DEF'),
    ('31', 6, 'أحمد عبد الحليم',        'DEF'),
    ('31', 7, 'محمد إبراهيم',           'DEF'),
    ('31', 8, 'محمد مستر',              'DEF'),
    ('31', 9, 'أويس',                   'DEF'),
    ('31', 10, 'منيب الجيلاني',         'MID'),
    ('31', 11, 'محمد صلاح',             'MID'),
    ('31', 12, 'ميسرة',                 'MID'),
    ('31', 13, 'عبد الباقي عبد العليم', 'MID'),
    ('31', 14, 'عماد عبد الحليم',       'MID'),
    ('31', 15, 'صبري',                  'MID'),
    ('31', 16, 'عبد الله عبد الناصر',   'MID'),
    ('31', 17, 'شيخ عبدالله',           'MID'),
    ('31', 18, 'هاشم حقار',             'MID'),
    ('31', 19, 'مبشر',                  'MID'),
    ('31', 20, 'مصطفى حلبي',            'FWD')
),
numbered as (
  select batch, seq, name, position,
         row_number() over (partition by batch, position order by seq) as rn
  from src
)
insert into public.uni_players
  (club_id, name, position, price, price_change, is_active)
select
  c.id,
  n.name,
  n.position,
  (case n.position
     when 'GK'  then least(4.5,  4.0 + 0.5 * (n.rn - 1))
     when 'DEF' then least(6.0,  4.5 + 0.1 * (n.rn - 1))
     when 'MID' then least(7.0,  5.0 + 0.2 * (n.rn - 1))
     else             least(10.0, 6.0 + 0.5 * (n.rn - 1))
   end)::numeric(4,1),
  0,
  true
from numbered n
join public.uni_clubs c on c.short_name = 'B' || n.batch
on conflict do nothing;
