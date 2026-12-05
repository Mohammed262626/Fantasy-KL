// FFM-style match card: a dark ticket with two team plates, a score/VS block
// in the middle, the kickoff band on the stub and a thin status bar at the
// bottom. Mirrors the squad builder's player plates so fixtures feel native.

import 'package:flutter/material.dart';

import '../../core/paper_theme.dart';
import '../../core/player_avatar.dart';
import '../../design/ffm_theme.dart';
import '../home/home_providers.dart';

class FfmMatchCard extends StatelessWidget {
  const FfmMatchCard({super.key, required this.fixture, this.index});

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
      clipBehavior: Clip.antiAlias,
      decoration: Ffm.plateCard(
        color: Ffm.plate,
        radius: BorderRadius.circular(8),
        border: const Color(0x33F6F1E7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // stub: ticket number + kickoff
          Container(
            color: Ffm.band,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              children: [
                if (index != null) ...[
                  Text('تذكرة ${_two(index!)}',
                      style: Ffm.label(9, color: Ffm.dim, spacing: 1)),
                  const SizedBox(width: 8),
                  Expanded(child: DashedLine(color: Ffm.faint, dash: 3, gap: 3)),
                  const SizedBox(width: 8),
                ] else
                  const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: postponed ? Ffm.injured : Ffm.panelSoft,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    postponed ? 'مؤجلة' : '${_day(f.kickoffAt)} · ${_time(f.kickoffAt)}',
                    style: Ffm.label(9, color: postponed ? Ffm.white : Ffm.dim),
                  ),
                ),
              ],
            ),
          ),
          DashedLine(color: Ffm.faint, dash: 6, gap: 4),
          // body: home | score / VS | away
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
            child: Row(
              children: [
                Expanded(child: _side(f.homeName, f.homeShort, f.homeGoals, alignEnd: false)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: played
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Ffm.panelSoft,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0x33F6F1E7)),
                          ),
                          child: Text('${f.homeGoals} — ${f.awayGoals}',
                              style: Ffm.num(22, color: Ffm.white, weight: FontWeight.w800)),
                        )
                      : Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: Ffm.panelSoft,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0x33F6F1E7)),
                          ),
                          child: Text('ضد', style: Ffm.num(11, color: Ffm.gold)),
                        ),
                ),
                Expanded(child: _side(f.awayName, f.awayShort, f.awayGoals, alignEnd: true)),
              ],
            ),
          ),
          if (f.venue.isNotEmpty) ...[
            DashedLine(color: Ffm.faint, dash: 3, gap: 3),
            Container(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
              child: Row(
                children: [
                  const Icon(Icons.place_outlined, size: 12, color: Ffm.dim),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(f.venue,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Ffm.label(9, color: Ffm.dim)),
                  ),
                ],
              ),
            ),
          ],
          SizedBox(
            height: kFfmBarHeight,
            child: Container(color: Ffm.statusColor(played ? 'played' : f.status)),
          ),
        ],
      ),
    );
  }

  Widget _side(String name, String short, int? goals, {required bool alignEnd}) {
    final color = Ffm.kit(short);
    return Column(
      crossAxisAlignment: alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: alignEnd ? TextDirection.rtl : TextDirection.ltr,
          children: [
            SizedBox(
              width: 26,
              height: 30,
              child: CustomPaint(
                painter: JerseyPainter(
                  color: color,
                  number: RegExp(r'(\d+)').firstMatch(short)?.group(1),
                  numberColor: Ffm.white,
                ),
              ),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                name.isEmpty ? 'دفعة' : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: alignEnd ? TextAlign.right : TextAlign.left,
                style: Ffm.title(11, height: 1.15),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text(
            short.isEmpty ? '—' : short,
            style: const TextStyle(
              fontSize: 8,
              height: 1.1,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ],
    );
  }
}