import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme.dart';
import '../home/home_providers.dart';
import 'pitch_providers.dart';

/// Arabic count for gameweeks: 1 → جولة واحدة, 2 → جولتين, … 
String _gwWord(int n) {
  if (n == 1) return 'جولة واحدة';
  if (n == 2) return 'جولتين';
  if (n <= 10) return '$n جولات';
  return '$n جولة';
}

/// 4-cell stats row under the deadline banner (design/05-pitch element #3).
///
/// De-AI rule: every cell is traceable to a provider, and an unknown value
/// renders `—` — never a zero and never an invented percentage.
class PitchStatsRow extends ConsumerWidget {
  const PitchStatsRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(latestGwResultProvider).value;
    final average = ref.watch(gwAverageProvider).value;
    final board = ref.watch(leaderboardProvider).value;
    final entry = ref.watch(entryProvider).value;
    final publishedGws = ref
            .watch(gameweeksProvider)
            .value
            ?.where((g) => g.isPublished)
            .length ??
        0;

    LBRow? me;
    if (board != null && entry != null) {
      for (final r in board) {
        if (r.entryId == entry.id) {
          me = r;
          break;
        }
      }
    }

    final gwDelta = (result == null || average == null)
        ? '—'
        : '${result.totalPoints - average >= 0 ? '+' : ''}'
            '${(result.totalPoints - average).round()} عن المعدل';

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
      decoration: BoxDecoration(
        color: K.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: K.lineDark),
      ),
      child: Row(
        children: [
          _cell('نقاط الجولة', result == null ? '—' : '${result.totalPoints}', gwDelta),
          _divider(),
          _cell('الترتيب العام', me == null ? '—' : '#${me.overallRank}',
              board == null || board.isEmpty ? '—' : 'من ${board.length}'),
          _divider(),
          _cell('إجمالي النقاط',
              entry == null ? '—' : entry.totalPoints.toStringAsFixed(0),
              publishedGws == 0 ? '—' : 'بعد ${_gwWord(publishedGws)}'),
          _divider(),
          _cell('تبديل مجاني', entry == null ? '—' : '${entry.bank}', 'FT متاح'),
        ],
      ),
    );
  }

  Widget _divider() => Container(width: 1, height: 34, color: K.lineDark);

  Widget _cell(String label, String value, String sub) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 9.5, color: K.textDim),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            style: GoogleFonts.jetBrainsMono(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: K.primary,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 8.5, color: K.textDim),
          ),
        ],
      ),
    );
  }
}
