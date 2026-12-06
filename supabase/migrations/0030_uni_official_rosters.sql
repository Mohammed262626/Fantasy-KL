-- =========================================================
-- 0030 — Official rosters (Excel `players_by_batch (1).xlsx`)
-- =========================================================
-- Replaces the placeholder player names with the official list supplied by
-- the league (81 players across batches 30/33/34/35, positions GK/DEF/MID/FWD).
--
-- ⚠️ Destructive on purpose: every player row is replaced, so squads, results,
-- transfers and player stats that referenced the old names are cleared first.
-- Fixtures, gameweeks, clubs, profiles and feed posts are untouched.
--
-- Prices are derived per position (same ranges used by earlier rosters):
--   GK 4.0–4.5 · DEF 4.5–6.0 · MID 5.0–7.0 · FWD 6.0–10.0

delete from public.uni_squad_results;
delete from public.uni_transfers;
delete from public.uni_player_stats;
delete from public.uni_squad_players;
delete from public.uni_squads;
delete from public.uni_players;

with src(batch, seq, name, position) as (
  values
  ('30', 1, 'تاج السر حاج حمد', 'GK'),
  ('30', 2, 'أمجد عز الدين', 'GK'),
  ('30', 3, 'العاقب يوسف', 'GK'),
  ('30', 4, 'محمد بشير', 'DEF'),
  ('30', 5, 'قصي أسامة', 'DEF'),
  ('30', 6, 'يوسف العشاي', 'DEF'),
  ('30', 7, 'علاء الدين الخليفة', 'DEF'),
  ('30', 8, 'مصطفى صلاح الدين', 'DEF'),
  ('30', 9, 'إبراهيم الحاج', 'DEF'),
  ('30', 10, 'آصف عبد الله', 'MID'),
  ('30', 11, 'مازن عمر', 'MID'),
  ('30', 12, 'محمد عبده', 'MID'),
  ('30', 13, 'حسن عجورة', 'MID'),
  ('30', 14, 'مصطفى جمال', 'MID'),
  ('30', 15, 'فارس عبد السلام', 'FWD'),
  ('30', 16, 'باسل الجيلي', 'FWD'),
  ('30', 17, 'بدر الزمان جعفر', 'FWD'),
  ('30', 18, 'مزمل عمر', 'FWD'),
  ('30', 19, 'علي عثمان', 'FWD'),
  ('30', 20, 'أمجد إسماعيل', 'FWD'),
  ('33', 1, 'قصي فتح الرحمن', 'GK'),
  ('33', 2, 'مجتبى علي', 'DEF'),
  ('33', 3, 'صفوان تاج الدين', 'DEF'),
  ('33', 4, 'محمد عباس', 'DEF'),
  ('33', 5, 'انس عبد الله', 'DEF'),
  ('33', 6, 'صديق بابكر', 'DEF'),
  ('33', 7, 'منيب محمد', 'MID'),
  ('33', 8, 'عبد الناصر علي', 'MID'),
  ('33', 9, 'محمد موسى', 'MID'),
  ('33', 10, 'صلاح جمال', 'MID'),
  ('33', 11, 'محمد عبد الله', 'MID'),
  ('33', 12, 'محمد عثمان كجراي', 'MID'),
  ('33', 13, 'عبد الرحمن احمد', 'MID'),
  ('33', 14, 'عبد الرحيم أبا يزيد', 'FWD'),
  ('33', 15, 'فتح الرحمن اسماعيل', 'FWD'),
  ('33', 16, 'محمد عبد الرحمن', 'FWD'),
  ('33', 17, 'مصطفى بدر الدين', 'FWD'),
  ('33', 18, 'احمد عز الدين', 'FWD'),
  ('33', 19, 'محمد اسماعيل', 'FWD'),
  ('33', 20, 'عبد الوهاب خالد', 'FWD'),
  ('34', 1, 'طارق', 'GK'),
  ('34', 2, 'أنس', 'GK'),
  ('34', 3, 'محمد مأمون', 'DEF'),
  ('34', 4, 'مشعل', 'DEF'),
  ('34', 5, 'محمد عبدالناصر', 'DEF'),
  ('34', 6, 'عباس', 'DEF'),
  ('34', 7, 'الأمين', 'DEF'),
  ('34', 8, 'ذا النون', 'DEF'),
  ('34', 9, 'معاذ حسين', 'DEF'),
  ('34', 10, 'صالح', 'DEF'),
  ('34', 11, 'أحمد إبراهيم', 'MID'),
  ('34', 12, 'حازم عبدالمنعم', 'MID'),
  ('34', 13, 'حسن موسى', 'MID'),
  ('34', 14, 'ساجد', 'MID'),
  ('34', 15, 'حاتم', 'MID'),
  ('34', 16, 'يهوذا', 'MID'),
  ('34', 17, 'نافع', 'FWD'),
  ('34', 18, 'محمد الرشيد', 'FWD'),
  ('34', 19, 'جعفر', 'FWD'),
  ('34', 20, 'أحمد حامد', 'FWD'),
  ('35', 1, 'ابوبكر موسى', 'GK'),
  ('35', 2, 'علم الدين طه', 'DEF'),
  ('35', 3, 'صلاح الدين محمد', 'DEF'),
  ('35', 4, 'بليغ حمزة', 'DEF'),
  ('35', 5, 'محمد حامد', 'DEF'),
  ('35', 6, 'محمد عصام', 'DEF'),
  ('35', 7, 'الامين محمد', 'DEF'),
  ('35', 8, 'الرشيد عمر', 'MID'),
  ('35', 9, 'محمد مأمون', 'MID'),
  ('35', 10, 'نصرالدين', 'MID'),
  ('35', 11, 'الامين موسى', 'MID'),
  ('35', 12, 'عبدالقادر عمار', 'MID'),
  ('35', 13, 'حسان حامد', 'MID'),
  ('35', 14, 'محمد هاشم', 'MID'),
  ('35', 15, 'عباس احمد', 'FWD'),
  ('35', 16, 'احمد حسان', 'FWD'),
  ('35', 17, 'عثمان مححوب', 'FWD'),
  ('35', 18, 'صويلح صالح', 'FWD'),
  ('35', 19, 'محمد ياسر', 'FWD'),
  ('35', 20, 'عزالدين محمد', 'FWD'),
  ('35', 21, 'محمد عمر', 'FWD')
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
join public.uni_clubs c on c.short_name = 'B' || n.batch;

-- A club can never list the same name twice in the same position.
create unique index if not exists uni_players_club_name_pos_uq
  on public.uni_players (club_id, name, position);

