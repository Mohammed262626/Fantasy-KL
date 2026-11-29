import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/skeleton_pages.dart';
import '../../core/theme.dart';

/// قواعد اللعبة — Rules (design/03-rules) — live data from app.scoring_rules
class RulesScreen extends StatefulWidget {
  const RulesScreen({super.key});

  @override
  State<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends State<RulesScreen> {
  List<Map<String, dynamic>>? _rules;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await Supabase.instance.client.from('scoring_rules').select().order('points', ascending: false);
    if (mounted) setState(() => _rules = List<Map<String, dynamic>>.from(r));
  }

  static const _sections = <(String, List<(String, String)>)>[
    ('التشكيلة', [
      ('الميزانية', '١٠٠.٠ مل'),
      ('الحجم', '١٥ لاعباً: ٢ حراس + ٥ دفاع + ٥ وسط + ٣ هجوم'),
      ('التشكيلة', '١١ أساسياً + ٤ بدلاء'),
      ('التقييد', 'من الفريق الحقيقي الواحد: ٣ لاعبين كحد أقصى'),
    ]),
    ('الكابتن', [
      ('الكابتن', 'نقاطه تُضاعف ×٢ كل جولة'),
      ('النائب', 'يحل محله تلقائياً إذا لم يلعب'),
    ]),
    ('الانتقالات', [
      ('المجانية', 'انتقال واحد مجاني كل جولة (تتراكم حتى ٥)'),
      ('الإضافية', 'كل انتقال إضافي −٤ نقاط'),
    ]),
    ('الرقاقات', [
      ('راحة البنك', 'جميع التشكيلة (١٥) تحسب نقاطها'),
      ('الكابتن ثلاثي', 'كابتنك يحصل ×٣ بدل ×٢'),
      ('اللياقة', 'Free Hit — انتقالات غير محدودة بلا خصم لجولة واحدة'),
    ]),
    ('التأجيل', [
      ('المباريات المؤجلة', 'تُنسب للجولة التي تُلعب فيها فعلياً'),
    ]),
  ];

  @override
  Widget build(BuildContext context) {
    final headline = Theme.of(context).textTheme.headlineSmall;
    return Scaffold(
      appBar: AppBar(title: const Text('قواعد اللعبة')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // scoring table from DB
          Container(
            padding: const EdgeInsets.all(16),
            decoration: kCard(radius: KRadius.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('نظام النقاط', style: headline?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                if (_rules == null)
                  const RulesSkeleton()
                else
                  for (final r in _rules!)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          Expanded(child: Text(r['label'] as String, style: const TextStyle(fontSize: 13))),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: ((r['points'] as int) < 0) ? K.red.withValues(alpha: 0.15) : K.cyan.withValues(alpha: 0.15),
                              borderRadius: KRadius.sm,
                            ),
                            child: Text('${r['points'] > 0 ? '+' : ''}${r['points']}',
                                style: TextStyle(
                                    color: (r['points'] as int) < 0 ? K.red : K.cyan,
                                    fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          for (final (title, rows) in _sections) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: kCard(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: headline?.copyWith(fontWeight: FontWeight.w700, fontSize: 18)),
                  const SizedBox(height: 10),
                  for (final (k, v) in rows)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('•  ', style: TextStyle(color: K.cyan, fontWeight: FontWeight.w800)),
                          Text('$k: ', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          Expanded(child: Text(v, style: const TextStyle(color: K.textDim, fontSize: 13, height: 1.5))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}
