import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/player_avatar.dart';
import '../../l10n/app_strings.dart';
import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

/// Screen 6 — gameweek arrows + matches grouped by date.
class FixturesScreen extends ConsumerStatefulWidget {
  const FixturesScreen({super.key});

  @override
  ConsumerState<FixturesScreen> createState() => _FixturesScreenState();
}

class _FixturesScreenState extends ConsumerState<FixturesScreen> {
  String? _gwId; // null = current gameweek

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final gws = ref.watch(uniGameweeksProvider).value ?? const <UniGameweek>[];
    final current = ref.watch(uniCurrentGameweekProvider).value;

    if (gws.isEmpty) {
      return UniPage(
        title: s.t('Fixtures'),
        subtitle: s.t('Matches by gameweek'),
        child: UniStub(
          icon: Icons.calendar_month_outlined,
          title: s.t('No fixtures yet'),
          message: s.t('The admin has not published a gameweek schedule.'),
        ),
      );
    }

    final selected = gws.where((g) => g.id == _gwId).firstOrNull ??
        current ??
        gws.first;
    final fixturesAsync = ref.watch(uniFixturesProvider(selected.id));

    return UniPage(
      title: s.t('Fixtures'),
      subtitle: s.t('Matches by gameweek'),
      actions: [
        IconButton(
          tooltip: s.t('Refresh'),
          onPressed: () => ref.invalidate(uniFixturesProvider(selected.id)),
          icon: Icon(Icons.refresh_rounded, size: 21, color: Uni.dim),
        ),
      ],
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: _picker(gws, selected),
          ),
          Expanded(
            child: fixturesAsync.when(
              loading: () => Center(
                child: CircularProgressIndicator(color: Uni.accent),
              ),
              error: (e, _) => Center(
                child: TextButton(
                  onPressed: () => ref.invalidate(uniFixturesProvider(selected.id)),
                  child: Text(s.t('Retry')),
                ),
              ),
              data: (fixtures) {
                if (fixtures.isEmpty) {
                  return Center(
                    child: Text(
                        '${s.t('No matches for gameweek')} ${selected.number}.',
                        style: Uni.body(12, color: Uni.dim)),
                  );
                }
                final groups = <DateTime, List<UniFixture>>{};
                for (final f in fixtures) {
                  final d = f.kickoffAt;
                  final key = DateTime(d.year, d.month, d.day);
                  groups.putIfAbsent(key, () => []).add(f);
                }
                final days = groups.keys.toList()..sort();

                return ListView(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 22),
                  children: [
                    for (final day in days) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(2, 6, 2, 6),
                        child: Row(
                          children: [
                            Icon(Icons.event_rounded,
                                size: 14, color: Uni.dim),
                            const SizedBox(width: 6),
                            Text(_dateLabel(day),
                                style: Uni.title(11.5, color: Uni.dim)),
                            const SizedBox(width: 8),
                            Expanded(
                                child: Divider(color: Uni.line, height: 1)),
                          ],
                        ),
                      ),
                      for (final f in groups[day]!)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 7),
                          child: _matchRow(f),
                        ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _picker(List<UniGameweek> gws, UniGameweek selected) {
    final idx = gws.indexWhere((g) => g.id == selected.id);
    final hasPrev = idx > 0;
    final hasNext = idx >= 0 && idx < gws.length - 1;

    return Row(
      children: [
        _arrow(
          Icons.chevron_left_rounded,
          hasPrev,
          () => setState(() => _gwId = gws[idx - 1].id),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: Uni.card(color: Uni.surface2),
            child: Column(
              children: [
                Text('${_t('Gameweek')} ${selected.number}', style: Uni.title(14)),
                const SizedBox(height: 1),
                Text(
                  selected.isFinished
                      ? _t('Results confirmed')
                      : selected.isOpen
                          ? _t('Deadline open')
                          : _t('Locked'),
                  style: Uni.body(9.5,
                      color: selected.isFinished
                          ? Uni.accent
                          : selected.isOpen
                              ? Uni.dim
                              : Uni.warn),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        _arrow(
          Icons.chevron_right_rounded,
          hasNext,
          () => setState(() => _gwId = gws[idx + 1].id),
        ),
      ],
    );
  }

  Widget _arrow(IconData icon, bool enabled, VoidCallback onTap) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 42,
        height: 48,
        alignment: Alignment.center,
        decoration: Uni.card(
          color: Uni.surface2,
          radius: BorderRadius.circular(11),
          border: enabled ? Uni.line : Uni.line.withValues(alpha: 0.4),
        ),
        child: Icon(icon, size: 22, color: enabled ? Uni.accent : Uni.faint),
      ),
    );
  }

  Widget _matchRow(UniFixture f) {
    final postponed = f.status == 'postponed';
    final time = f.played
        ? '${f.homeGoals} — ${f.awayGoals}'
        : postponed
            ? 'PP'
            : _timeLabel(f.kickoffAt);

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      decoration: Uni.card(),
      child: Row(
        children: [
          Expanded(child: _side(f.homeClub, fallback: f.homeClubId, end: false)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Uni.surface2,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: Uni.line),
            ),
            child: Text(time,
                style: Uni.num(f.played ? 15 : 10.5,
                    color: f.played ? Uni.accent : Uni.text,
                    weight: FontWeight.w800)),
          ),
          Expanded(child: _side(f.awayClub, fallback: f.awayClubId, end: true)),
        ],
      ),
    );
  }

  Widget _side(UniClub? club, {required String fallback, required bool end}) {
    final digits = _digits(club?.shortName);
    final (body, sleeve, numColor) = Uni.kit(int.tryParse(digits ?? '') ?? -1);
    return Row(
      mainAxisAlignment: end ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        if (!end) ...[
          SizedBox(
            width: 26,
            height: 28,
            child: CustomPaint(
              painter: JerseyPainter(
                color: body,
                sleeveColor: sleeve,
                number: digits,
                numberColor: numColor,
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Column(
            crossAxisAlignment:
                end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Text(
                club?.name ?? fallback,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: end ? TextAlign.right : TextAlign.left,
                style: Uni.title(11),
              ),
              Text(club?.shortName ?? '',
                  style: Uni.num(8, color: Uni.faint)),
            ],
          ),
        ),
        if (end) ...[
          const SizedBox(width: 6),
          SizedBox(
            width: 26,
            height: 28,
            child: CustomPaint(
              painter: JerseyPainter(
                color: body,
                sleeveColor: sleeve,
                number: digits,
                numberColor: numColor,
              ),
            ),
          ),
        ],
      ],
    );
  }

  static String? _digits(String? short) {
    if (short == null || short.isEmpty) return null;
    return RegExp(r'(\d+)').firstMatch(short)?.group(1);
  }

  static String _dateLabel(DateTime d) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${days[d.weekday - 1]} ${d.day} ${months[d.month - 1]}';
  }

  static String _timeLabel(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '$h:$m ${d.hour >= 12 ? 'PM' : 'AM'}';
  }

  String _t(String key) => AppStrings.of(context).t(key);
}