-- =========================================================
-- 0036 — Batch 12 (الدفعة 12 — مختبرات)
-- =========================================================
-- Adds the Batch 12 Labs club and its 15 players. Purely additive.
--
-- Note: this batch has a single goalkeeper (البراء عادل); managers take their
-- second GK from another club. Other positions: 4 DEF · 5 MID · 5 FWD.
--
-- Prices follow the same per-position formula as migrations 0030/0035.

insert into public.uni_clubs (name, short_name, color)
values ('Batch 12 Labs', 'B12', '#6B4E8E')
on conflict (short_name) do nothing;

with src(batch, seq, name, position) as (
  values
    ('12', 1, 'محمد بابكر',         'MID'),
    ('12', 2, 'محمد الفاتح',        'DEF'),
    ('12', 3, 'يحي احمد',           'DEF'),
    ('12', 4, 'حسن الياقوت',        'MID'),
    ('12', 5, 'البراء عادل',        'GK'),
    ('12', 6, 'منتصر يوسف',         'FWD'),
    ('12', 7, 'اليسع محمد',         'MID'),
    ('12', 8, 'ابراهيم احمد',       'MID'),
    ('12', 9, 'محمد فيصل',          'FWD'),
    ('12', 10, 'وائل عبدالله',      'FWD'),
    ('12', 11, 'محمد عبده',         'MID'),
    ('12', 12, 'راشد حبيب',         'FWD'),
    ('12', 13, 'خير الله رضا',      'DEF'),
    ('12', 14, 'سعد عبدالله',       'FWD'),
    ('12', 15, 'مازن نور الجليل',   'DEF')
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
