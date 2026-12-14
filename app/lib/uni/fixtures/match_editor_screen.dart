import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../l10n/app_strings.dart';
import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';
import 'match_common.dart';

/// Admin-only match editor: the line-ups, the phase controls with an editable
/// clock, the event timeline and the publish lock.
///
/// Every write goes through the `uni_match_admin_*` RPCs, which validate the
/// data server-side (players on the pitch, a second yellow only after a first,
/// no events before kick-off) and reject edits once the result is published.
/// A server recalculation follows each write, so the fixture score and the
/// per-player numbers always match the timeline.
class MatchEditorScreen extends ConsumerWidget {
  const MatchEditorScreen({super.key, required this.fixtureId});

  final String fixtureId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final fixture = ref.watch(uniFixtureProvider(fixtureId)).value;
    final state = ref.watch(uniMatchStateProvider(fixtureId)).value;
    final lineups = ref.watch(uniMatchLineupsProvider(fixtureId)).value;
    final events = ref.watch(uniMatchEventsProvider(fixtureId)).value;
    final players = ref.watch(uniPlayersProvider).value;

    final ready =
        fixture != null && lineups != null && events != null && players != null;

    return Scaffold(
      backgroundColor: Uni.bg,
      appBar: AppBar(
        backgroundColor: Uni.bg,
        foregroundColor: Uni.text,
        elevation: 0,
        title: Text(s.t('Match editor'), style: Uni.title(17)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
      ),
      body: !ready
          ? Center(child: CircularProgressIndicator(color: Uni.accent))
          : _Editor(
              fixture: fixture,
              state: state,
              lineups: lineups,
              events: events,
              players: players,
            ),
    );
  }
}

class _Editor extends ConsumerStatefulWidget {
  const _Editor({
    required this.fixture,
    required this.state,
    required this.lineups,
    required this.events,
    required this.players,
  });

  final UniFixture fixture;
  final UniMatchState? state;
  final List<UniMatchLineup> lineups;
  final List<UniMatchEvent> events;
  final List<UniPlayer> players;

  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  bool _busy = false;

  UniFixture get f => widget.fixture;
  bool get published => widget.state?.isPublished ?? false;
  String get phase => widget.state?.phase ?? 'setup';

  void _invalidate() {
    ref.invalidate(uniMatchStateProvider(f.id));
    ref.invalidate(uniMatchLineupsProvider(f.id));
    ref.invalidate(uniMatchEventsProvider(f.id));
    ref.invalidate(uniFixtureProvider(f.id));
  }

  Future<void> _run(
    Future<void> Function() action,
    String success,
  ) async {
    if (_busy) return;
    final s = AppStrings.of(context);
    setState(() => _busy = true);
    try {
      await action();
      _invalidate();
      if (mounted) showUniToast(context, s.t(success));
    } catch (e) {
      if (mounted) {
        showUniToast(
          context,
          matchErrorText(s, e, fallback: 'Could not save the change.'),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setPhase(String next, int suggested) async {
    final s = AppStrings.of(context);
    final label = switch (next) {
      'first' => s.t('Start match'),
      'half' => s.t('End first half'),
      'second' => s.t('Start second half'),
      _ => s.t('End match'),
    };
    final minute = await showUniSheet<int>(
      context: context,
      builder: (_) => _ClockSheet(title: label, initial: suggested),
    );
    if (minute == null) return;
    await _run(
      () => ref.read(uniDbProvider).rpc('uni_match_admin_phase', params: {
        'p_fixture': f.id,
        'p_phase': next,
        'p_clock': minute,
      }),
      'Saved.',
    );
  }

  Future<void> _publish() async {
    final s = AppStrings.of(context);
    final ok = await showUniConfirm(
      context,
      title: s.t('Publish result'),
      message: s.t(
        'Lock the result and mark the match as played? You can reopen it later.',
      ),
      confirmLabel: s.t('Publish result'),
    );
    if (!ok) return;
    await _run(
      () => ref.read(uniDbProvider).rpc('uni_match_admin_publish', params: {
        'p_fixture': f.id,
      }),
      'Result published.',
    );
  }

  Future<void> _reopen() async {
    final s = AppStrings.of(context);
    final ok = await showUniConfirm(
      context,
      title: s.t('Reopen match'),
      message: s.t('Reopening lets you change the result again.'),
      confirmLabel: s.t('Reopen match'),
    );
    if (!ok) return;
    await _run(
      () => ref.read(uniDbProvider).rpc('uni_match_admin_reopen', params: {
        'p_fixture': f.id,
      }),
      'Match reopened.',
    );
  }

  Future<void> _undo() async {
    final s = AppStrings.of(context);
    if (widget.events.isEmpty) return;
    final ok = await showUniConfirm(
      context,
      title: s.t('Undo'),
      message: s.t('Remove the most recently added event?'),
      confirmLabel: s.t('Undo'),
      danger: true,
    );
    if (!ok) return;
    await _run(
      () => ref.read(uniDbProvider).rpc('uni_match_admin_undo', params: {
        'p_fixture': f.id,
      }),
      'Undone.',
    );
  }

  Future<void> _openSetup(UniClub club) async {
    final players = widget.players.where((p) => p.clubId == club.id).toList();
    final existing =
        widget.lineups.where((l) => l.clubId == club.id).toList();
    await showUniSheet<bool>(
      context: context,
      builder: (_) => _SetupSheet(
        fixture: f,
        club: club,
        players: players,
        existing: existing,
      ),
    );
    _invalidate();
  }

  Future<void> _openEvent(UniMatchEvent? editing) async {
    await showUniSheet<bool>(
      context: context,
      builder: (_) => _EventSheet(
        fixture: f,
        state: widget.state,
        lineups: widget.lineups,
        events: widget.events,
        editing: editing,
      ),
    );
    _invalidate();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final home = f.homeClubId;
    final away = f.awayClubId;

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
          children: [
            _header(s),
            const SizedBox(height: 14),
            if (!published) ...[
              _phaseButtons(s),
              const SizedBox(height: 10),
            ],
            _setupCards(s, home, away),
            const SizedBox(height: 16),
            _timelineHeader(s),
            const SizedBox(height: 6),
            _timeline(s, home, away),
            const SizedBox(height: 14),
            if (!published)
              SizedBox(
                height: 58,
                child: FilledButton.icon(
                  onPressed:
                      phase == 'setup' ? null : () => _openEvent(null),
                  icon: const Icon(Icons.add_rounded, size: 22),
                  label: Text(s.t('Add event'), style: Uni.title(15)),
                  style: FilledButton.styleFrom(
                    backgroundColor: Uni.accent,
                    foregroundColor: Uni.onAccent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(Uni.rBtn),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            if (published)
              SizedBox(
                height: 54,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _reopen,
                  icon: const Icon(Icons.lock_open_rounded),
                  label: Text(s.t('Reopen match'), style: Uni.title(14)),
                ),
              )
            else
              SizedBox(
                height: 54,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _publish,
                  icon: const Icon(Icons.publish_rounded),
                  label: Text(s.t('Publish result'), style: Uni.title(14)),
                  style: FilledButton.styleFrom(
                    backgroundColor: Uni.green,
                    foregroundColor: Colors.black,
                  ),
                ),
              ),
          ],
        ),
        if (_busy)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(minHeight: 2),
          ),
      ],
    );
  }

  Widget _header(AppStrings s) {
    final state = widget.state;
    final label = published
        ? s.t('Published')
        : switch (phase) {
            'first' => s.t('First half'),
            'half' => s.t('HT'),
            'second' => s.t('Second half'),
            'full' => s.t('Full Time'),
            _ => s.t('Not started'),
          };
    return Container(
      decoration: Uni.card(),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: _clubHead(f.homeClub, f.homeClubId)),
              Text(
                '${f.homeGoals ?? 0} — ${f.awayGoals ?? 0}',
                style: Uni.num(30),
              ),
              Expanded(child: _clubHead(f.awayClub, f.awayClubId)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: published
                      ? Uni.green.withValues(alpha: 0.15)
                      : Uni.surface3,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: published
                        ? Uni.green.withValues(alpha: 0.5)
                        : Uni.line,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      published
                          ? Icons.check_circle_rounded
                          : Icons.timer_outlined,
                      size: 13,
                      color: published ? Uni.green : Uni.dim,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      published
                          ? label
                          : '$label · ${state?.clock ?? 0}′',
                      style: Uni.num(10.5, color: Uni.dim),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _clubHead(UniClub? club, String fallback) => Column(
        children: [
          matchShirt(club, width: 40),
          const SizedBox(height: 5),
          Text(
            club?.name ?? fallback,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: Uni.title(11.5),
          ),
        ],
      );

  Widget _phaseButtons(AppStrings s) {
    final items = <(String, String, int)>[
      ('first', s.t('Start match'), 0),
      ('half', s.t('End first half'), 45),
      ('second', s.t('Start second half'), 45),
      ('full', s.t('End match'), 90),
    ];
    return Column(
      children: [
        for (var i = 0; i < items.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: _phaseButton(items[i].$2, items[i].$1, items[i].$3),
                ),
                const SizedBox(width: 8),
                if (i + 1 < items.length)
                  Expanded(
                    child: _phaseButton(
                      items[i + 1].$2,
                      items[i + 1].$1,
                      items[i + 1].$3,
                    ),
                  )
                else
                  const Spacer(),
              ],
            ),
          ),
      ],
    );
  }

  Widget _phaseButton(String label, String phaseId, int suggested) {
    // Highlight the natural next step.
    final next = switch (phase) {
      'setup' => 'first',
      'first' => 'half',
      'half' => 'second',
      'second' => 'full',
      _ => '',
    };
    final active = phaseId == next;
    return SizedBox(
      height: 50,
      child: OutlinedButton(
        onPressed: _busy ? null : () => _setPhase(phaseId, suggested),
        style: OutlinedButton.styleFrom(
          backgroundColor: active ? Uni.accent.withValues(alpha: 0.12) : null,
          side: BorderSide(color: active ? Uni.accent : Uni.line),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: Uni.title(11.5, color: active ? Uni.accent : Uni.text),
        ),
      ),
    );
  }

  Widget _setupCards(AppStrings s, String home, String away) {
    return Row(
      children: [
        Expanded(
          child: _setupCard(s, f.homeClub, home),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _setupCard(s, f.awayClub, away),
        ),
      ],
    );
  }

  Widget _setupCard(AppStrings s, UniClub? club, String clubId) {
    final starters = widget.lineups
        .where((l) => l.clubId == clubId && l.isStarter)
        .toList();
    final formation = _formation(starters);
    return InkWell(
      onTap: published || club == null ? null : () => _openSetup(club),
      borderRadius: BorderRadius.circular(Uni.rCard),
      child: Container(
        decoration: Uni.card(color: Uni.surface2),
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
        child: Column(
          children: [
            matchShirt(club, width: 34),
            const SizedBox(height: 6),
            Text(
              club?.shortName ?? '',
              style: Uni.title(12),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              starters.isEmpty
                  ? s.t('Add the line-ups first.')
                  : '${s.t('Formation')} $formation · ${starters.length}',
              textAlign: TextAlign.center,
              style: Uni.body(9.5, color: starters.isEmpty ? Uni.warn : Uni.dim),
            ),
          ],
        ),
      ),
    );
  }

  String _formation(List<UniMatchLineup> starters) {
    int count(String pos) => starters
        .where((l) => (l.player?.position ?? 'MID') == pos)
        .length;
    return '${count('DEF')}-${count('MID')}-${count('FWD')}';
  }

  Widget _timelineHeader(AppStrings s) {
    return Row(
      children: [
        Text(s.t('Events'), style: Uni.title(13.5)),
        const Spacer(),
        if (!published && widget.events.isNotEmpty)
          TextButton.icon(
            onPressed: _busy ? null : _undo,
            icon: const Icon(Icons.undo_rounded, size: 16),
            label: Text(s.t('Undo')),
          ),
      ],
    );
  }

  Widget _timeline(AppStrings s, String home, String away) {
    if (widget.events.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Text(
          s.t('No events yet.'),
          textAlign: TextAlign.center,
          style: Uni.body(12, color: Uni.dim),
        ),
      );
    }
    final sorted = [...widget.events]
      ..sort((a, b) {
        final byMinute = b.minute.compareTo(a.minute);
        return byMinute != 0 ? byMinute : b.clock.compareTo(a.clock);
      });

    return Column(
      children: [
        for (var i = 0; i < sorted.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == sorted.length - 1 ? 0 : 8),
            child: _timelineRow(s, sorted[i], sorted[i].clubId == home),
          ),
      ],
    );
  }

  Widget _timelineRow(AppStrings s, UniMatchEvent e, bool isHome) {
    final icon = MatchEventIcon(kind: e.kind, size: 15);
    final label = Text(
      e.isSub
          ? '${e.player?.name ?? ''} → ${e.subIn?.name ?? ''}'
          : (e.player?.name ?? ''),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: isHome ? TextAlign.left : TextAlign.right,
      style: Uni.body(12),
    );

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: isHome
          ? [icon, const SizedBox(width: 6), Flexible(child: label)]
          : [Flexible(child: label), const SizedBox(width: 6), icon],
    );

    return InkWell(
      onTap: published ? null : () => _openEvent(e),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: Uni.card(
          color: Uni.surface2,
          radius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Expanded(
              child: isHome
                  ? content
                  : const SizedBox(width: double.infinity),
            ),
            SizedBox(
              width: 46,
              child: Text(
                e.clockLabel,
                textAlign: TextAlign.center,
                style: Uni.num(11.5, color: Uni.dim),
              ),
            ),
            Expanded(
              child: isHome
                  ? const SizedBox(width: double.infinity)
                  : Row(children: [const Spacer(), content]),
            ),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- clock sheet

class _ClockSheet extends StatefulWidget {
  const _ClockSheet({required this.title, required this.initial});

  final String title;
  final int initial;

  @override
  State<_ClockSheet> createState() => _ClockSheetState();
}

class _ClockSheetState extends State<_ClockSheet> {
  late final TextEditingController _controller =
      TextEditingController(text: '${widget.initial}');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return UniSheetFrame(
      title: widget.title,
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: s.t('Minute')),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.t('Cancel')),
        ),
        FilledButton(
          onPressed: () {
            final v = int.tryParse(_controller.text.trim());
            if (v != null && v >= 0 && v <= 130) Navigator.of(context).pop(v);
          },
          child: Text(s.t('Save')),
        ),
      ],
    );
  }
}

// --------------------------------------------------------------- setup sheet

class _SetupSheet extends ConsumerStatefulWidget {
  const _SetupSheet({
    required this.fixture,
    required this.club,
    required this.players,
    required this.existing,
  });

  final UniFixture fixture;
  final UniClub club;
  final List<UniPlayer> players;
  final List<UniMatchLineup> existing;

  @override
  ConsumerState<_SetupSheet> createState() => _SetupSheetState();
}

class _SetupSheetState extends ConsumerState<_SetupSheet> {
  final Set<String> _starters = {};
  final Set<String> _bench = {};
  String? _captain;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    for (final l in widget.existing) {
      if (l.isStarter) {
        _starters.add(l.playerId);
        if (l.isCaptain) _captain = l.playerId;
      } else {
        _bench.add(l.playerId);
      }
    }
  }

  String get _formation {
    int count(String pos) => widget.players
        .where((p) => _starters.contains(p.id) && p.position == pos)
        .length;
    return '${count('DEF')}-${count('MID')}-${count('FWD')}';
  }

  List<UniPlayer> get _byPosition {
    const order = {'GK': 0, 'DEF': 1, 'MID': 2, 'FWD': 3};
    final list = [...widget.players]
      ..sort((a, b) => (order[a.position] ?? 4).compareTo(order[b.position] ?? 4));
    return list;
  }

  void _toggleStarter(String id) {
    setState(() {
      if (_starters.contains(id)) {
        _starters.remove(id);
        if (_captain == id) _captain = null;
      } else if (_starters.length < 11) {
        _starters.add(id);
        _bench.remove(id);
      }
    });
  }

  void _toggleBench(String id) {
    setState(() {
      if (_bench.contains(id)) {
        _bench.remove(id);
      } else if (!_starters.contains(id)) {
        _bench.add(id);
      }
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    final s = AppStrings.of(context);
    if (_starters.length != 11) {
      showUniToast(context, s.t('Pick 11 starters.'), error: true);
      return;
    }
    final keepers = widget.players
        .where((p) => _starters.contains(p.id) && p.isGk)
        .length;
    if (keepers != 1) {
      showUniToast(context, s.t('The two XIs need one goalkeeper.'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(uniDbProvider).rpc('uni_match_admin_setup', params: {
        'p_fixture': widget.fixture.id,
        'p_club': widget.club.id,
        'p_starters': _starters.toList(),
        'p_bench': _bench.toList(),
        'p_captain': _captain,
      });
      if (mounted) {
        showUniToast(context, s.t('Setup saved.'));
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        showUniToast(
          context,
          matchErrorText(s, e, fallback: 'Could not save the setup.'),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final benchable =
        _byPosition.where((p) => !_starters.contains(p.id)).toList();

    return UniSheetFrame(
      title: '${s.t('Starters')} · ${widget.club.shortName}',
      subtitle: '${s.t('Formation')} $_formation · ${_starters.length}/11',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in _byPosition)
                _playerChip(
                  p,
                  selected: _starters.contains(p.id),
                  onTap: () => _toggleStarter(p.id),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(s.t('Captain'), style: Uni.title(12.5)),
          const SizedBox(height: 6),
          if (_starters.isEmpty)
            Text(s.t('Pick 11 starters.'), style: Uni.body(11.5, color: Uni.dim))
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in _byPosition.where(
                  (p) => _starters.contains(p.id),
                ))
                  _tinyChip(
                    p.name,
                    selected: _captain == p.id,
                    onTap: () => setState(
                      () => _captain = _captain == p.id ? null : p.id,
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 16),
          Text(
            '${s.t('Bench')} (${_bench.length})',
            style: Uni.title(12.5),
          ),
          const SizedBox(height: 6),
          if (benchable.isEmpty)
            Text(s.t('Pick 11 starters.'), style: Uni.body(11.5, color: Uni.dim))
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in benchable)
                  _tinyChip(
                    p.name,
                    selected: _bench.contains(p.id),
                    onTap: () => _toggleBench(p.id),
                  ),
              ],
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.t('Cancel')),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(s.t('Save setup')),
        ),
      ],
    );
  }

  Widget _playerChip(UniPlayer p, {required bool selected, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? Uni.accent.withValues(alpha: 0.14) : Uni.surface2,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? Uni.accent : Uni.line),
        ),
        child: Text(
          '${p.position} ${p.name}',
          style: Uni.body(10.5, color: selected ? Uni.accent : Uni.text),
        ),
      ),
    );
  }

  Widget _tinyChip(String label, {required bool selected, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? Uni.accent : Uni.surface2,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? Uni.accent : Uni.line),
        ),
        child: Text(
          label,
          style: Uni.body(10.5, color: selected ? Uni.onAccent : Uni.text),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- event sheet

class _EventSheet extends ConsumerStatefulWidget {
  const _EventSheet({
    required this.fixture,
    required this.state,
    required this.lineups,
    required this.events,
    this.editing,
  });

  final UniFixture fixture;
  final UniMatchState? state;
  final List<UniMatchLineup> lineups;
  final List<UniMatchEvent> events;
  final UniMatchEvent? editing;

  @override
  ConsumerState<_EventSheet> createState() => _EventSheetState();
}

class _EventSheetState extends ConsumerState<_EventSheet> {
  static const _kinds = [
    'goal',
    'owngoal',
    'yellow',
    'yellow2',
    'red',
    'sub',
    'penmiss',
    'pensave',
    'save',
    'mom',
  ];

  late String _kind = widget.editing?.kind ?? 'goal';
  late String _clubId = widget.editing?.clubId ?? widget.fixture.homeClubId;
  String? _playerId;
  String? _assistId;
  String? _subInId;
  late int _period = widget.editing?.period ??
      ((widget.state?.phase ?? 'first') == 'second' ? 2 : 1);
  late final TextEditingController _minute = TextEditingController(
    text: '${widget.editing?.clock ?? widget.state?.clock ?? 1}',
  );
  final String _clientId = const Uuid().v4();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      _playerId = e.playerId;
      _assistId = e.assistPlayerId;
      _subInId = e.subInPlayerId;
    }
  }

  @override
  void dispose() {
    _minute.dispose();
    super.dispose();
  }

  bool _onPitch(String playerId) {
    final evs = widget.events.where((e) => e.id != widget.editing?.id);
    final lineup = widget.lineups
        .where((l) => l.playerId == playerId)
        .toList();
    if (lineup.isEmpty) return false;
    final off = evs.any(
      (e) => e.playerId == playerId && (e.isSub || e.isSentOff),
    );
    if (off) return false;
    if (lineup.first.isStarter) return true;
    return evs.any((e) => e.isSub && e.subInPlayerId == playerId);
  }

  List<UniMatchLineup> get _pitch => widget.lineups
      .where((l) => l.clubId == _clubId && _onPitch(l.playerId))
      .toList();

  List<UniMatchLineup> get _subInCandidates => widget.lineups
      .where((l) =>
          l.clubId == _clubId && !l.isStarter && !_onPitch(l.playerId))
      .toList();

  List<UniMatchLineup> get _selectable {
    if (_kind == 'yellow2') {
      return _pitch
          .where((l) => widget.events.any(
                (e) =>
                    e.kind == 'yellow' &&
                    e.playerId == l.playerId &&
                    e.id != widget.editing?.id,
              ))
          .toList();
    }
    return _pitch;
  }

  Future<void> _save() async {
    if (_busy) return;
    final s = AppStrings.of(context);
    final minute = int.tryParse(_minute.text.trim());
    if (minute == null || minute < 0 || minute > 130) {
      showUniToast(context, s.t('The event is before kick-off.'), error: true);
      return;
    }
    if (_playerId == null) {
      showUniToast(context, s.t('Pick a player first.'), error: true);
      return;
    }
    if (_kind == 'sub' && _subInId == null) {
      showUniToast(context, s.t('Pick the player coming on.'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      if (widget.editing == null) {
        await ref.read(uniDbProvider).rpc('uni_match_admin_add_event', params: {
          'p_fixture': widget.fixture.id,
          'p_kind': _kind,
          'p_player': _playerId,
          'p_assist': _kind == 'goal' ? _assistId : null,
          'p_sub_in': _kind == 'sub' ? _subInId : null,
          'p_period': _period,
          'p_clock': minute,
          'p_client_id': _clientId,
        });
      } else {
        await ref.read(uniDbProvider).rpc(
          'uni_match_admin_edit_event',
          params: {
            'p_event': widget.editing!.id,
            'p_kind': _kind,
            'p_player': _playerId,
            'p_assist': _kind == 'goal' ? _assistId : null,
            'p_sub_in': _kind == 'sub' ? _subInId : null,
            'p_period': _period,
            'p_clock': minute,
          },
        );
      }
      if (mounted) {
        showUniToast(
          context,
          s.t(widget.editing == null ? 'Event added.' : 'Event updated.'),
        );
        if (widget.editing == null && _kind == 'red') {
          await _offerBan(s);
        }
        if (mounted) Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        showUniToast(
          context,
          matchErrorText(s, e, fallback: 'Could not save the event.'),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// A red card *suggests* a ban, but never blocks: the admin is offered the
  /// suspension here and can always set it later in Teams &amp; players.
  Future<void> _offerBan(AppStrings s) async {
    final player = _playerId;
    if (player == null) return;
    final ok = await showUniConfirm(
      context,
      title: s.t('Red card'),
      message: s.t('Suspend this player for the next gameweek?'),
      confirmLabel: s.t('Set suspended'),
    );
    if (!ok || !mounted) return;
    try {
      await ref
          .read(uniDbProvider)
          .from('uni_players')
          .update({'status': 'suspended'}).eq('id', player);
    } catch (_) {
      // Warn-only: a failed nudge must not stop the admin from publishing.
    }
  }

  Future<void> _delete() async {
    final s = AppStrings.of(context);
    final ok = await showUniConfirm(
      context,
      title: s.t('Delete event'),
      message: widget.editing?.player?.name,
      confirmLabel: s.t('Delete'),
      danger: true,
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await ref.read(uniDbProvider).rpc('uni_match_admin_delete_event', params: {
        'p_event': widget.editing!.id,
      });
      if (mounted) {
        showUniToast(context, s.t('Event deleted.'));
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        showUniToast(
          context,
          matchErrorText(s, e, fallback: 'Could not save the event.'),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final home = widget.fixture.homeClub;
    final away = widget.fixture.awayClub;

    return UniSheetFrame(
      title: s.t(widget.editing == null ? 'Add event' : 'Edit event'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.t('Type'), style: Uni.title(12)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final k in _kinds)
                _choice(
                  s.t(eventLabel(k)),
                  _kind == k,
                  () => setState(() {
                    _kind = k;
                    _assistId = null;
                    _subInId = null;
                    if (k == 'sub') _playerId = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(s.t('Team'), style: Uni.title(12)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              for (final c in [home, away])
                if (c != null)
                  _choice(
                    c.shortName,
                    _clubId == c.id,
                    () => setState(() {
                      _clubId = c.id;
                      _playerId = null;
                      _assistId = null;
                      _subInId = null;
                    }),
                  ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            _kind == 'sub' ? s.t('Player off') : s.t('Player'),
            style: Uni.title(12),
          ),
          const SizedBox(height: 6),
          _playerWrap(_selectable, _playerId, (id) {
            setState(() {
              _playerId = id;
              if (_assistId == id) _assistId = null;
            });
          }),
          if (_kind == 'sub') ...[
            const SizedBox(height: 14),
            Text(s.t('Player on'), style: Uni.title(12)),
            const SizedBox(height: 6),
            _playerWrap(_subInCandidates, _subInId, (id) {
              setState(() => _subInId = id);
            }),
          ],
          if (_kind == 'goal') ...[
            const SizedBox(height: 14),
            Text(s.t('Assist (optional)'), style: Uni.title(12)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _choice(
                  s.t('None'),
                  _assistId == null,
                  () => setState(() => _assistId = null),
                ),
                for (final l in _selectable.where((l) => l.playerId != _playerId))
                  _choice(
                    l.player?.name ?? '',
                    _assistId == l.playerId,
                    () => setState(() => _assistId = l.playerId),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _minute,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: s.t('Minute')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.t('Clock'), style: Uni.title(12)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        for (final p in [1, 2])
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: _choice(
                              '${s.t('Half')} $p',
                              _period == p,
                              () => setState(() => _period = p),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        if (widget.editing != null)
          TextButton(
            onPressed: _busy ? null : _delete,
            style: TextButton.styleFrom(foregroundColor: Uni.warn),
            child: Text(s.t('Delete')),
          ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(s.t('Cancel')),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(s.t('Save')),
        ),
      ],
    );
  }

  Widget _playerWrap(
    List<UniMatchLineup> players,
    String? selected,
    ValueChanged<String> onTap,
  ) {
    if (players.isEmpty) {
      return Text(
        AppStrings.of(context).t('That player is not in the line-up.'),
        style: Uni.body(11.5, color: Uni.dim),
      );
    }
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final l in players)
          _choice(
            l.player?.name ?? '',
            selected == l.playerId,
            () => onTap(l.playerId),
          ),
      ],
    );
  }

  Widget _choice(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? Uni.accent : Uni.surface2,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? Uni.accent : Uni.line),
        ),
        child: Text(
          label,
          style: Uni.body(10.5, color: selected ? Uni.onAccent : Uni.text),
        ),
      ),
    );
  }
}