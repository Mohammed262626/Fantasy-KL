import 'package:flutter/material.dart';

import '../features/home/home_providers.dart';
import 'paper_theme.dart';

/// One match as a paper ticket: perforated top stub, both sides with their
/// batch chip, and the venue line. Shared by the home dashboard and the
/// fixtures screen.
class MatchTicket extends StatelessWidget {
  const MatchTicket({super.key, required this.fixture, this.index});

  final FFixture fixture;

  /// 1-based ticket number shown on the stub (optional).
  final int? index;

  static String _two(int v) => v.toString().padLeft(2, '0');

  static String _day(DateTime utc) {
    final d = utc.toLocal();
    const days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
    return days[d.weekday - 1];
  }

  static String _time(DateTime utc) {
    final d = utc.toLocal();
    final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '$h12:${_two(d.minute)} ${d.hour >= 12 ? 'م' : 'ص'}';
  }

  @override
  Widget build(BuildContext context) {
    final f = fixture;
    final postponed = f.status == 'postponed';
    final played = f.homeGoals != null && f.awayGoals != null;

    return Container(
      decoration: paperCard(radius: 4, shadow: false).copyWith(
        boxShadow: [BoxShadow(color: P.ink, offset: Offset(0, 4), blurRadius: 0)],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // stub
            Container(
              color: P.paperShade,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  if (index != null) ...[
                    Text('تذكرة ${_two(index!)}',
                        style: pLabel(9, color: P.muted, spacing: 1)),
                    const SizedBox(width: 8),
                  ],
                  Expanded(child: DashedLine(color: P.hair, dash: 3, gap: 3)),
                  const SizedBox(width: 8),
                  Text(
                    postponed ? 'مؤجلة' : '${_day(f.kickoffAt)} · ${_time(f.kickoffAt)}',
                    style: pLabel(9.5, color: postponed ? P.rust : P.inkSoft),
                  ),
                ],
              ),
            ),
            DashedLine(color: P.inkSoft, dash: 6, gap: 4),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: Row(
                children: [
                  Expanded(child: _side(f.homeName, f.homeShort, alignEnd: false)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: played
                        ? Text('${f.homeGoals} — ${f.awayGoals}',
                            style: pNum(26, color: P.ink))
                        : Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              border: kEdge(width: 1.6),
                              borderRadius: BorderRadius.circular(2),
                            ),
                            child: Text('ضد', style: pLabel(10, color: P.ink)),
                          ),
                  ),
                  Expanded(child: _side(f.awayName, f.awayShort, alignEnd: true)),
                ],
              ),
            ),
            if (f.venue.isNotEmpty) ...[
              DashedLine(color: P.hair, dash: 3, gap: 3),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 7, 12, 9),
                child: Row(
                  children: [
                    PIcon(PIconType.pin, size: 12, color: P.muted),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(f.venue,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: pLabel(9.5, color: P.muted)),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _side(String name, String short, {required bool alignEnd}) {
    final color = batchColor(short);
    return Column(
      crossAxisAlignment: alignEnd ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      children: [
        Text(
          name.isEmpty ? 'دفعة' : name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: alignEnd ? TextAlign.left : TextAlign.right,
          style: pTitle(12.5),
        ),
        const SizedBox(height: 5),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
              child: Text(
                short.isEmpty ? '—' : short,
                style: pLabel(8.5, color: P.paper, spacing: 0.6),
              ),
            ),
            const SizedBox(width: 4),
            Text(short.isEmpty ? '' : batchLabel(short),
                style: pLabel(9, color: P.muted)),
          ],
        ),
      ],
    );
  }
}
