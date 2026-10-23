-- KaMSA Fantasy — 0006: position-aware scoring
--
-- Points now depend on the player's position (FPL-style):
--   goals        GK/DEF 6, MID 5, FWD 4
--   clean sheets GK/DEF 4, MID 1, FWD 0
--   conceded     -1 per 2 conceded (GK and DEF only)
--   saves        +1 per 3 saves (GK only)
--   appearance +1, assist +3, MOTM +3, yellow -2, red -5, own goal 0
--
-- The publish-gameweek edge function hardcodes the same numbers (see RULES in
-- supabase/functions/publish-gameweek/index.ts). This migration only keeps the
-- user-facing rules list (app.scoring_rules) shown on the Rules screen in sync.

delete from app.scoring_rules;

insert into app.scoring_rules (key, label, points) values
  ('gk_goal',         'هدف (حارس) / Goal (GK)',                      6),
  ('def_goal',        'هدف (دفاع) / Goal (DEF)',                     6),
  ('mid_goal',        'هدف (وسط) / Goal (MID)',                      5),
  ('fwd_goal',        'هدف (هجوم) / Goal (FWD)',                     4),
  ('clean_sheet_gk',  'شباك نظيفة (حارس) / Clean sheet (GK)',        4),
  ('clean_sheet_def', 'شباك نظيفة (دفاع) / Clean sheet (DEF)',       4),
  ('assist',          'صناعة / Assist',                              3),
  ('motm',            'رجل المباراة / MOTM',                         3),
  ('appearance',      'مشاركة / Appearance',                         1),
  ('saves_per3',      'كل 3 تصديات (حارس) / 3 saves (GK)',           1),
  ('clean_sheet_mid', 'شباك نظيفة (وسط) / Clean sheet (MID)',        1),
  ('own_goal',        'هدف عكسي / Own goal',                         0),
  ('conceded_per2',   'كل هدفين في مرماه (حارس/دفاع) / 2 conceded', -1),
  ('yellow',          'بطاقة صفراء / Yellow card',                   -2),
  ('red',             'بطاقة حمراء / Red card',                      -5);
