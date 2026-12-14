import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme.dart';
import '../admin_providers.dart';
import '../admin_widgets.dart';

/// Admin > Match editor — the line-ups, the phase controls with an editable
/// clock and the event timeline, rebuilt in the panel's `K` design (the mobile
/// app's editor uses the `Uni` design and cannot be reused as-is).
///
/// Every write goes through the `uni_match_admin_*` RPCs, which validate the
/// data server-side (players on the pitch, a second yellow only after a first,
/// no events before kick-off) and reject edits once the result is published.
/// A server recalculation follows each write, so the fixture score and the
/// per-player numbers always match the timeline.
class MatchEditorPage extends ConsumerStatefulWidget {
  const MatchEditorPage({super.key, required this.fixtureId, this.label});

  final String fixtureId;
  final String? label;

  @override
  ConsumerState<MatchEditorPage> createState() => _MatchEditorPageState();
}

class _MatchEditorPageState extends ConsumerState<MatchEditorPage> {
  bool _busy = false;

  void _invalidate() {
    ref.invalidate(adminFixtureProvider(widget.fixtureId));
    ref.invalidate(adminMatchStateProvider(widget.fixtureId));
    ref.invalidate(adminMatchLineupsProvider(widget.fixtureId));
    ref.invalidate(adminMatchEventsProvider(widget.fixtureId));
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      _invalidate();
      if (mounted) adminSnack(context, success);
    } catch (e) {
      if (mounted) {
        adminSnack(context, _matchError(e), error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<int?> _askClock(String title, int initial) async {
    final controller = TextEditingController(text: '$initial');
    final value = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: K.surface,
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: adminField('الدقيقة'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final v = int.tryParse(controller.text.trim());
              if (v != null && v >= 0 && v <= 130) Navigator.pop(ctx, v);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    controller.dispose();
    return value;
  }

  Future<void> _setPhase(String next, int suggested) async {
    final minute = await _askClock(_phaseActionLabel(next), suggested);
    if (minute == null) return;
    await _run(
      () => Supabase.instance.client.rpc('uni_match_admin_phase', params: {
        'p_fixture': widget.fixtureId,
        'p_phase': next,
        'p_clock': minute,
      }),
      'تم حفظ حالة المباراة',
    );
  }

  Future<bool> _confirm(String title, String message,
      {String confirmLabel = 'تأكيد', bool danger = false}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: K.surface,
        title: Text(title),
        content: Text(message, style: TextStyle(color: K.textDim)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
                backgroundColor: danger ? K.red : K.cyan,
                foregroundColor: danger ? Colors.white : K.canvas),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _publish() async {
    final ok = await _confirm('نشر النتيجة',
        'قفل النتيجة واعتبار المباراة ملعوبة؟ يمكنك إعادة فتحها لاحقاً.',
        confirmLabel: 'نشر');
    if (!ok) return;
    await _run(
      () => Supabase.instance.client
          .rpc('uni_match_admin_publish', params: {'p_fixture': widget.fixtureId}),
      'تم نشر النتيجة',
    );
  }

  Future<void> _reopen() async {
    final ok = await _confirm('إعادة فتح المباراة',
        'سيسمح ذلك بتعديل النتيجة مرة أخرى.',
        confirmLabel: 'إعادة الفتح');
    if (!ok) return;
    await _run(
      () => Supabase.instance.client
          .rpc('uni_match_admin_reopen', params: {'p_fixture': widget.fixtureId}),
      'تمت إعادة فتح المباراة',
    );
  }

  Future<void> _undo(List<Map<String, dynamic>> events) async {
    if (events.isEmpty) return;
    final ok = await _confirm('تراجع', 'إزالة آخر حدث مضاف؟',
        confirmLabel: 'تراجع', danger: true);
    if (!ok) return;
    await _run(
      () => Supabase.instance.client
          .rpc('uni_match_admin_undo', params: {'p_fixture': widget.fixtureId}),
      'تم التراجع',
    );
  }

  Future<void> _openSetup(
    Map<String, dynamic> club,
    List<Map<String, dynamic>> clubPlayers,
    List<Map<String, dynamic>> existing,
  ) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => _SetupDialog(
        fixtureId: widget.fixtureId,
        club: club,
        players: clubPlayers,
        existing: existing,
      ),
    );
    _invalidate();
  }

  Future<void> _openEvent(
    Map<String, dynamic> fixture,
    Map<String, dynamic>? state,
    List<Map<String, dynamic>> lineups,
    List<Map<String, dynamic>> events,
    Map<String, dynamic>? editing,
  ) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => _EventDialog(
        fixtureId: widget.fixtureId,
        fixture: fixture,
        state: state,
        lineups: lineups,
        events: events,
        editing: editing,
      ),
    );
    _invalidate();
  }

  @override
  Widget build(BuildContext context) {
    final fixtureAsync = ref.watch(adminFixtureProvider(widget.fixtureId));
    final stateAsync = ref.watch(adminMatchStateProvider(widget.fixtureId));
    final lineupsAsync = ref.watch(adminMatchLineupsProvider(widget.fixtureId));
    final eventsAsync = ref.watch(adminMatchEventsProvider(widget.fixtureId));
    final players = ref.watch(adminPlayersProvider).value ?? const [];

    final ready = fixtureAsync.hasValue &&
        stateAsync.hasValue &&
        lineupsAsync.hasValue &&
        eventsAsync.hasValue;

    final fixture = fixtureAsync.value;
    final home = _map(fixture?['home_club']);
    final away = _map(fixture?['away_club']);
    final title = widget.label ??
        '${home?['short_name'] ?? home?['name'] ?? '؟'} × '
            '${away?['short_name'] ?? away?['name'] ?? '؟'}';

    return Scaffold(
      backgroundColor: K.canvas,
      appBar: AppBar(
        backgroundColor: K.header,
        foregroundColor: K.text,
        title: Text('محرر المباراة — $title'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: !ready
          ? Center(child: CircularProgressIndicator(color: K.cyan))
          : fixture == null
              ? Center(
                  child: Text('تعذر تحميل المباراة',
                      style: TextStyle(color: K.textDim)))
              : Stack(
                  children: [
                    _body(
                      fixture: fixture,
                      state: stateAsync.value,
                      lineups: lineupsAsync.value ?? const [],
                      events: eventsAsync.value ?? const [],
                      players: players,
                    ),
                    if (_busy)
                      const Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: LinearProgressIndicator(minHeight: 3),
                      ),
                  ],
                ),
    );
  }

  Widget _body({
    required Map<String, dynamic> fixture,
    required Map<String, dynamic>? state,
    required List<Map<String, dynamic>> lineups,
    required List<Map<String, dynamic>> events,
    required List<Map<String, dynamic>> players,
  }) {
    final published = state?['is_published'] == true;
    final phase = (state?['phase'] ?? 'setup').toString();
    final homeClub = _map(fixture['home_club']);
    final awayClub = _map(fixture['away_club']);
    final homeId = fixture['home_club_id'] as String?;
    final awayId = fixture['away_club_id'] as String?;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _header(fixture, state, homeClub, awayClub, published, phase),
        const SizedBox(height: 14),
        if (!published) ...[
          _phaseButtons(phase),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: _setupCard(
                club: homeClub,
                clubId: homeId,
                lineups: lineups,
                players: players,
                published: published,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _setupCard(
                club: awayClub,
                clubId: awayId,
                lineups: lineups,
                players: players,
                published: published,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const AdminSectionTitle('الأحداث'),
            const Spacer(),
            if (!published && events.isNotEmpty)
              TextButton.icon(
                onPressed: _busy ? null : () => _undo(events),
                icon: const Icon(Icons.undo, size: 18),
                label: const Text('تراجع'),
              ),
          ],
        ),
        if (events.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text('لا أحداث بعد.',
                textAlign: TextAlign.center,
                style: TextStyle(color: K.textDim)),
          )
        else
          for (final e in _sortedEvents(events))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _timelineRow(fixture, homeClub, awayClub, e, published),
            ),
        const SizedBox(height: 14),
        if (!published)
          SizedBox(
            height: 50,
            child: FilledButton.icon(
              onPressed: phase == 'setup'
                  ? null
                  : () => _openEvent(fixture, state, lineups, events, null),
              icon: const Icon(Icons.add, size: 20),
              label: const Text('إضافة حدث',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              style: FilledButton.styleFrom(
                  backgroundColor: K.cyan, foregroundColor: K.canvas),
            ),
          ),
        const SizedBox(height: 12),
        if (published)
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _reopen,
              icon: const Icon(Icons.lock_open, size: 18),
              label: const Text('إعادة فتح المباراة',
                  style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          )
        else
          SizedBox(
            height: 50,
            child: FilledButton.icon(
              onPressed: _busy ? null : _publish,
              icon: const Icon(Icons.publish, size: 18),
              label: const Text('نشر النتيجة',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              style: FilledButton.styleFrom(
                  backgroundColor: K.emerald, foregroundColor: K.canvas),
            ),
          ),
      ],
    );
  }

  Widget _header(
    Map<String, dynamic> fixture,
    Map<String, dynamic>? state,
    Map<String, dynamic>? home,
    Map<String, dynamic>? away,
    bool published,
    String phase,
  ) {
    final score =
        '${fixture['home_goals'] ?? 0} — ${fixture['away_goals'] ?? 0}';
    final label = published
        ? 'منشورة'
        : switch (phase) {
            'first' => 'الشوط الأول',
            'half' => 'بين الشوطين',
            'second' => 'الشوط الثاني',
            'full' => 'نهاية المباراة',
            _ => 'لم تبدأ',
          };
    final stateColor = published ? K.emerald : K.textDim;
    return AdminCard(
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: _clubHead(home, 'الرئيسي')),
              Text(score,
                  style:
                      const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
              Expanded(child: _clubHead(away, 'الضيف')),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AdminBadge(
                published
                    ? label
                    : '$label · ${state?['clock'] ?? 0}′',
                stateColor,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _clubHead(Map<String, dynamic>? club, String fallback) => Column(
        children: [
          Text(
            _clubLabel(club, fallback),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
        ],
      );

  Widget _phaseButtons(String phase) {
    final items = <(String, String, int)>[
      ('first', 'انطلاق المباراة', 0),
      ('half', 'نهاية الشوط الأول', 45),
      ('second', 'انطلاق الشوط الثاني', 45),
      ('full', 'نهاية المباراة', 90),
    ];
    final next = switch (phase) {
      'setup' => 'first',
      'first' => 'half',
      'half' => 'second',
      'second' => 'full',
      _ => '',
    };
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 48,
              child: OutlinedButton(
                onPressed: _busy ? null : () => _setPhase(items[i].$1, items[i].$3),
                style: OutlinedButton.styleFrom(
                  backgroundColor: items[i].$1 == next
                      ? K.cyan.withValues(alpha: 0.12)
                      : null,
                  side: BorderSide(
                      color: items[i].$1 == next ? K.cyan : K.lineDark),
                ),
                child: Text(
                  items[i].$2,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: items[i].$1 == next ? K.cyan : K.text,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _setupCard({
    required Map<String, dynamic>? club,
    required String? clubId,
    required List<Map<String, dynamic>> lineups,
    required List<Map<String, dynamic>> players,
    required bool published,
  }) {
    final starters = lineups
        .where((l) => l['club_id'] == clubId && l['is_starter'] == true)
        .toList();
    final clubPlayers = players
        .where((p) => p['club_id'] == clubId && p['is_active'] != false)
        .toList();
    final existing =
        lineups.where((l) => l['club_id'] == clubId).toList();
    return InkWell(
      onTap: published || clubId == null || club == null
          ? null
          : () => _openSetup(club, clubPlayers, existing),
      borderRadius: KRadius.lg,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: kCard(),
        child: Column(
          children: [
            Text(
              _clubLabel(club, ''),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              starters.isEmpty
                  ? 'أضف التشكيل'
                  : 'الخطة ${_formation(starters)} · ${starters.length}/11',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 10.5,
                  color: starters.isEmpty ? K.amber : K.textDim),
            ),
            const SizedBox(height: 6),
            Text('اضغط للإعداد',
                style: TextStyle(fontSize: 9.5, color: K.textDim)),
          ],
        ),
      ),
    );
  }

  Widget _timelineRow(
    Map<String, dynamic> fixture,
    Map<String, dynamic>? home,
    Map<String, dynamic>? away,
    Map<String, dynamic> e,
    bool published,
  ) {
    final isHome = e['club_id'] == fixture['home_club_id'];
    final club = isHome ? home : away;
    final player = _map(e['player']);
    final subIn = _map(e['sub_in']);
    final kind = (e['kind'] ?? 'goal').toString();
    final name = kind == 'sub'
        ? '${player?['name'] ?? ''} ← ${subIn?['name'] ?? ''}'
        : (player?['name'] ?? '');
    return InkWell(
      onTap: published ? null : () => _openEventEdit(e),
      borderRadius: KRadius.lg,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: kCard(color: K.panel),
        child: Row(
          children: [
            SizedBox(
              width: 46,
              child: Text(
                _clockLabel(e),
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: K.textDim),
              ),
            ),
            _EventIcon(kind: kind),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            AdminBadge(_clubLabel(club, ''), K.cyan),
            if (!published) ...[
              const SizedBox(width: 6),
              Icon(Icons.edit, size: 16, color: K.textDim),
            ],
          ],
        ),
      ),
    );
  }

  List<Map<String, dynamic>> _sortedEvents(List<Map<String, dynamic>> events) {
    final sorted = [...events];
    sorted.sort((a, b) {
      final byMinute = _i(b['minute']).compareTo(_i(a['minute']));
      return byMinute != 0 ? byMinute : _i(b['clock']).compareTo(_i(a['clock']));
    });
    return sorted;
  }

  Future<void> _openEventEdit(Map<String, dynamic> e) async {
    final fixture = ref.read(adminFixtureProvider(widget.fixtureId)).value;
    if (fixture == null) return;
    await _openEvent(
      fixture,
      ref.read(adminMatchStateProvider(widget.fixtureId)).value,
      ref.read(adminMatchLineupsProvider(widget.fixtureId)).value ?? const [],
      ref.read(adminMatchEventsProvider(widget.fixtureId)).value ?? const [],
      e,
    );
  }
}

// ------------------------------------------------------------- setup dialog

class _SetupDialog extends ConsumerStatefulWidget {
  const _SetupDialog({
    required this.fixtureId,
    required this.club,
    required this.players,
    required this.existing,
  });

  final String fixtureId;
  final Map<String, dynamic> club;
  final List<Map<String, dynamic>> players;
  final List<Map<String, dynamic>> existing;

  @override
  ConsumerState<_SetupDialog> createState() => _SetupDialogState();
}

class _SetupDialogState extends ConsumerState<_SetupDialog> {
  final Set<String> _starters = {};
  final Set<String> _bench = {};
  String? _captain;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    for (final l in widget.existing) {
      final pid = l['player_id'] as String;
      if (l['is_starter'] == true) {
        _starters.add(pid);
        if (l['is_captain'] == true) _captain = pid;
      } else {
        _bench.add(pid);
      }
    }
  }

  List<Map<String, dynamic>> get _byPosition {
    const order = {'GK': 0, 'DEF': 1, 'MID': 2, 'FWD': 3};
    final list = [...widget.players]
      ..sort((a, b) => (order[a['position']] ?? 4)
          .compareTo(order[b['position']] ?? 4));
    return list;
  }

  String get _formation {
    int count(String pos) => widget.players
        .where((p) => _starters.contains(p['id']) && p['position'] == pos)
        .length;
    return '${count('DEF')}-${count('MID')}-${count('FWD')}';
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
    if (_starters.length != 11) {
      adminSnack(context, 'اختر 11 أساسياً', error: true);
      return;
    }
    final keepers = widget.players
        .where((p) => _starters.contains(p['id']) && p['position'] == 'GK')
        .length;
    if (keepers != 1) {
      adminSnack(context, 'يجب وجود حارس واحد في التشكيل', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.rpc('uni_match_admin_setup', params: {
        'p_fixture': widget.fixtureId,
        'p_club': widget.club['id'],
        'p_starters': _starters.toList(),
        'p_bench': _bench.toList(),
        'p_captain': _captain,
      });
      if (!mounted) return;
      adminSnack(context, 'تم حفظ التشكيل');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) adminSnack(context, _matchError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final benchable =
        _byPosition.where((p) => !_starters.contains(p['id'])).toList();
    final captains = _byPosition
        .where((p) => _starters.contains(p['id']))
        .toList();
    return AlertDialog(
      backgroundColor: K.surface,
      title: Row(
        children: [
          Expanded(
            child: Text(
                'التشكيل · ${widget.club['short_name'] ?? widget.club['name']}'),
          ),
          Text('${_starters.length}/11',
              style: TextStyle(fontSize: 13, color: K.textDim)),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('الخطة $_formation',
                  style: TextStyle(fontSize: 12, color: K.textDim)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final p in _byPosition)
                    _ChoiceChip(
                      label: '${p['position']} ${p['name']}',
                      selected: _starters.contains(p['id']),
                      onTap: () => _toggleStarter(p['id'] as String),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              const AdminSectionTitle('القائد'),
              if (captains.isEmpty)
                Text('اختر 11 أساسياً',
                    style: TextStyle(fontSize: 11.5, color: K.textDim))
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in captains)
                      _ChoiceChip(
                        label: (p['name'] ?? '').toString(),
                        selected: _captain == p['id'],
                        onTap: () => setState(() =>
                            _captain = _captain == p['id'] ? null : p['id'] as String),
                      ),
                  ],
                ),
              const SizedBox(height: 16),
              AdminSectionTitle('البدلاء (${_bench.length})'),
              if (benchable.isEmpty)
                Text('لا بدلاء متاحون',
                    style: TextStyle(fontSize: 11.5, color: K.textDim))
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in benchable)
                      _ChoiceChip(
                        label: (p['name'] ?? '').toString(),
                        selected: _bench.contains(p['id']),
                        onTap: () => _toggleBench(p['id'] as String),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: _busy ? null : _save,
          style: FilledButton.styleFrom(
              backgroundColor: K.cyan, foregroundColor: K.canvas),
          child: Text(_busy ? '…' : 'حفظ التشكيل'),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------- event dialog

class _EventDialog extends ConsumerStatefulWidget {
  const _EventDialog({
    required this.fixtureId,
    required this.fixture,
    required this.state,
    required this.lineups,
    required this.events,
    this.editing,
  });

  final String fixtureId;
  final Map<String, dynamic> fixture;
  final Map<String, dynamic>? state;
  final List<Map<String, dynamic>> lineups;
  final List<Map<String, dynamic>> events;
  final Map<String, dynamic>? editing;

  @override
  ConsumerState<_EventDialog> createState() => _EventDialogState();
}

class _EventDialogState extends ConsumerState<_EventDialog> {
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

  late String _kind = (widget.editing?['kind'] ?? 'goal').toString();
  late String _clubId = (widget.editing?['club_id'] ??
          widget.fixture['home_club_id'])
      .toString();
  String? _playerId;
  String? _assistId;
  String? _subInId;
  late int _period = _i(widget.editing?['period'],
      (widget.state?['phase'] ?? 'first') == 'second' ? 2 : 1);
  late final TextEditingController _minute = TextEditingController(
      text: '${widget.editing?['clock'] ?? widget.state?['clock'] ?? 1}');
  final String _clientId = const Uuid().v4();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      _playerId = e['player_id'] as String?;
      _assistId = e['assist_player_id'] as String?;
      _subInId = e['sub_in_player_id'] as String?;
    }
  }

  @override
  void dispose() {
    _minute.dispose();
    super.dispose();
  }

  bool _isSub(Map<String, dynamic> e) => e['kind'] == 'sub';
  bool _isSentOff(Map<String, dynamic> e) =>
      e['kind'] == 'red' || e['kind'] == 'yellow2';

  bool _onPitch(String playerId) {
    final evs = widget.events.where((e) => e['id'] != widget.editing?['id']);
    final lineup =
        widget.lineups.where((l) => l['player_id'] == playerId).toList();
    if (lineup.isEmpty) return false;
    final off = evs.any(
        (e) => e['player_id'] == playerId && (_isSub(e) || _isSentOff(e)));
    if (off) return false;
    if (lineup.first['is_starter'] == true) return true;
    return evs.any((e) => _isSub(e) && e['sub_in_player_id'] == playerId);
  }

  List<Map<String, dynamic>> get _pitch => widget.lineups
      .where((l) => l['club_id'] == _clubId && _onPitch(l['player_id'] as String))
      .toList();

  List<Map<String, dynamic>> get _subInCandidates => widget.lineups
      .where((l) =>
          l['club_id'] == _clubId &&
          l['is_starter'] != true &&
          !_onPitch(l['player_id'] as String))
      .toList();

  List<Map<String, dynamic>> get _selectable {
    if (_kind == 'yellow2') {
      return _pitch
          .where((l) => widget.events.any((e) =>
              e['kind'] == 'yellow' &&
              e['player_id'] == l['player_id'] &&
              e['id'] != widget.editing?['id']))
          .toList();
    }
    return _pitch;
  }

  Future<void> _save() async {
    if (_busy) return;
    final minute = int.tryParse(_minute.text.trim());
    if (minute == null || minute < 0 || minute > 130) {
      adminSnack(context, 'الدقيقة غير صحيحة', error: true);
      return;
    }
    if (_playerId == null) {
      adminSnack(context, 'اختر لاعباً أولاً', error: true);
      return;
    }
    if (_kind == 'sub' && _subInId == null) {
      adminSnack(context, 'اختر اللاعب الداخل', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      if (widget.editing == null) {
        await Supabase.instance.client
            .rpc('uni_match_admin_add_event', params: {
          'p_fixture': widget.fixtureId,
          'p_kind': _kind,
          'p_player': _playerId,
          'p_assist': _kind == 'goal' ? _assistId : null,
          'p_sub_in': _kind == 'sub' ? _subInId : null,
          'p_period': _period,
          'p_clock': minute,
          'p_client_id': _clientId,
        });
      } else {
        await Supabase.instance.client
            .rpc('uni_match_admin_edit_event', params: {
          'p_event': widget.editing!['id'],
          'p_kind': _kind,
          'p_player': _playerId,
          'p_assist': _kind == 'goal' ? _assistId : null,
          'p_sub_in': _kind == 'sub' ? _subInId : null,
          'p_period': _period,
          'p_clock': minute,
        });
      }
      if (!mounted) return;
      adminSnack(context,
          widget.editing == null ? 'تمت إضافة الحدث' : 'تم تحديث الحدث');
      if (widget.editing == null && _kind == 'red') {
        await _offerBan();
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) adminSnack(context, _matchError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// A red card *suggests* a ban, but never blocks.
  Future<void> _offerBan() async {
    final player = _playerId;
    if (player == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: K.surface,
        title: const Text('بطاقة حمراء'),
        content: Text('إيقاف اللاعب عن الجولة القادمة؟',
            style: TextStyle(color: K.textDim)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('لا')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إيقاف')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await Supabase.instance.client
          .from('uni_players')
          .update({'status': 'suspended'}).eq('id', player);
    } catch (_) {
      // Warn-only: a failed nudge must not stop the admin from publishing.
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: K.surface,
        title: const Text('حذف الحدث؟'),
        content: Text('${_map(widget.editing?['player'])?['name'] ?? ''}',
            style: TextStyle(color: K.textDim)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: K.red),
              child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.rpc('uni_match_admin_delete_event',
          params: {'p_event': widget.editing!['id']});
      if (!mounted) return;
      adminSnack(context, 'تم حذف الحدث');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) adminSnack(context, _matchError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final home = _map(widget.fixture['home_club']);
    final away = _map(widget.fixture['away_club']);
    final clubs = [home, away].whereType<Map<String, dynamic>>().toList();

    return AlertDialog(
      backgroundColor: K.surface,
      title: Text(widget.editing == null ? 'إضافة حدث' : 'تعديل الحدث'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const AdminSectionTitle('النوع'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final k in _kinds)
                    _ChoiceChip(
                      label: _eventLabel(k),
                      selected: _kind == k,
                      onTap: () => setState(() {
                        _kind = k;
                        _assistId = null;
                        _subInId = null;
                        if (k == 'sub') _playerId = null;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              const AdminSectionTitle('الفريق'),
              Wrap(
                spacing: 6,
                children: [
                  for (final c in clubs)
                    _ChoiceChip(
                      label: (c['short_name'] ?? c['name'] ?? '').toString(),
                      selected: _clubId == c['id'],
                      onTap: () => setState(() {
                        _clubId = c['id'] as String;
                        _playerId = null;
                        _assistId = null;
                        _subInId = null;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              AdminSectionTitle(_kind == 'sub' ? 'اللاعب الخارج' : 'اللاعب'),
              _playerWrap(_selectable, _playerId, (id) {
                setState(() {
                  _playerId = id;
                  if (_assistId == id) _assistId = null;
                });
              }),
              if (_kind == 'sub') ...[
                const SizedBox(height: 14),
                const AdminSectionTitle('اللاعب الداخل'),
                _playerWrap(_subInCandidates, _subInId,
                    (id) => setState(() => _subInId = id)),
              ],
              if (_kind == 'goal') ...[
                const SizedBox(height: 14),
                AdminSectionTitle('صناعة الهدف (اختياري)'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _ChoiceChip(
                      label: 'بدون',
                      selected: _assistId == null,
                      onTap: () => setState(() => _assistId = null),
                    ),
                    for (final l in _selectable
                        .where((l) => l['player_id'] != _playerId))
                      _ChoiceChip(
                        label: (_map(l['player'])?['name'] ?? '').toString(),
                        selected: _assistId == l['player_id'],
                        onTap: () =>
                            setState(() => _assistId = l['player_id'] as String),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _minute,
                      keyboardType: TextInputType.number,
                      decoration: adminField('الدقيقة'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const AdminSectionTitle('الشوط'),
                        Wrap(
                          spacing: 6,
                          children: [
                            for (final p in [1, 2])
                              _ChoiceChip(
                                label: 'الشوط $p',
                                selected: _period == p,
                                onTap: () => setState(() => _period = p),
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
        ),
      ),
      actions: [
        if (widget.editing != null)
          TextButton(
            onPressed: _busy ? null : _delete,
            style: TextButton.styleFrom(foregroundColor: K.red),
            child: const Text('حذف'),
          ),
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('إلغاء')),
        FilledButton(
          onPressed: _busy ? null : _save,
          style: FilledButton.styleFrom(
              backgroundColor: K.cyan, foregroundColor: K.canvas),
          child: Text(_busy ? '…' : 'حفظ'),
        ),
      ],
    );
  }

  Widget _playerWrap(
    List<Map<String, dynamic>> players,
    String? selected,
    ValueChanged<String> onTap,
  ) {
    if (players.isEmpty) {
      return Text('لا يوجد لاعبون — أضف التشكيل أولاً',
          style: TextStyle(fontSize: 11.5, color: K.textDim));
    }
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final l in players)
          _ChoiceChip(
            label: (_map(l['player'])?['name'] ?? '').toString(),
            selected: selected == l['player_id'],
            onTap: () => onTap(l['player_id'] as String),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------------ helpers

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? K.cyan : K.panel,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? K.cyan : K.lineDark),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? K.canvas : K.text,
          ),
        ),
      ),
    );
  }
}

class _EventIcon extends StatelessWidget {
  const _EventIcon({required this.kind});

  final String kind;
  final double size = 16;

  @override
  Widget build(BuildContext context) {
    if (kind == 'yellow' || kind == 'yellow2' || kind == 'red') {
      return Container(
        width: size * 0.72,
        height: size,
        decoration: BoxDecoration(
          color: kind == 'yellow' ? K.amber : K.red,
          borderRadius: BorderRadius.circular(2),
        ),
      );
    }
    final (icon, color) = switch (kind) {
      'goal' => (Icons.sports_soccer, K.text),
      'owngoal' => (Icons.sports_soccer, K.red),
      'sub' => (Icons.swap_horiz, K.cyan),
      'penmiss' => (Icons.block, K.red),
      'pensave' => (Icons.pan_tool, K.emerald),
      'save' => (Icons.back_hand, K.emerald),
      'mom' => (Icons.star, K.gold),
      _ => (Icons.circle, K.textDim),
    };
    return Icon(icon, size: size, color: color);
  }
}

int _i(dynamic v, [int d = 0]) =>
    v is num ? v.toInt() : (int.tryParse('$v') ?? d);

Map<String, dynamic>? _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : null;

String _clubLabel(Map<String, dynamic>? club, String fallback) {
  if (club == null) return fallback;
  return (club['short_name'] ?? club['name'] ?? fallback).toString();
}

String _formation(List<Map<String, dynamic>> starters) {
  int count(String pos) => starters
      .where((l) => (_map(l['player'])?['position'] ?? 'MID') == pos)
      .length;
  return '${count('DEF')}-${count('MID')}-${count('FWD')}';
}

String _clockLabel(Map<String, dynamic> e) {
  final period = _i(e['period'], 1);
  final clock = _i(e['clock']);
  final minute = _i(e['minute']);
  if (period == 1 && clock > 45) return '45+${clock - 45}′';
  if (period == 2 && clock > 90) return '90+${clock - 90}′';
  return '$minute′';
}

String _phaseActionLabel(String phase) => switch (phase) {
      'first' => 'انطلاق المباراة',
      'half' => 'نهاية الشوط الأول',
      'second' => 'انطلاق الشوط الثاني',
      _ => 'نهاية المباراة',
    };

String _eventLabel(String kind) => switch (kind) {
      'goal' => 'هدف',
      'owngoal' => 'هدف عكسي',
      'yellow' => 'صفراء',
      'yellow2' => 'صفراء ثانية',
      'red' => 'حمراء',
      'sub' => 'تبديل',
      'penmiss' => 'جزاء مهدر',
      'pensave' => 'جزاء مصدّ',
      'save' => 'تصدٍّ',
      'mom' => 'رجل المباراة',
      _ => kind,
    };

/// Map a rejected `uni_match_admin_*` call (short server codes) to a readable
/// Arabic message.
String _matchError(Object error, {String fallback = 'تعذر الحفظ'}) {
  final code = error is PostgrestException ? error.message : error.toString();
  return switch (code) {
    'not_admin' => 'للأدمن فقط',
    'fixture_not_found' ||
    'event_not_found' ||
    'club_not_in_fixture' =>
      'تعذر تحميل المباراة',
    'match_published' => 'المباراة منشورة — أعد فتحها للتعديل',
    'starters_must_be_11' || 'duplicate_starter' || 'player_twice' =>
      'اختر 11 أساسياً',
    'must_have_one_keeper' => 'يجب وجود حارس واحد في التشكيل',
    'duplicate_bench' => 'لاعبو البدلاء يجب أن يكونوا مختلفين',
    'bad_phase' || 'match_not_started' => 'ابدأ المباراة أولاً',
    'bad_clock' || 'before_kickoff' => 'الحدث قبل انطلاق المباراة',
    'player_required' => 'اختر لاعباً أولاً',
    'sub_in_required' => 'اختر اللاعب الداخل',
    'sub_out_not_on_pitch' || 'player_not_on_pitch' =>
      'هذا اللاعب ليس على الملعب',
    'sub_in_already_on_pitch' => 'هذا اللاعب بالفعل على الملعب',
    'no_first_yellow' => 'الصفراء الثانية تحتاج صفراء أولى',
    'assist_only_on_goal' => 'الصناعة للأهداف فقط',
    'assist_equals_scorer' => 'لا يمكن أن يصنع اللاعب هدفه',
    'player_not_in_lineup' ||
    'starter_not_in_club' ||
    'bench_not_in_club' ||
    'sub_in_not_in_lineup' ||
    'player_not_found' ||
    'assist_not_in_lineup' =>
      'هذا اللاعب ليس في التشكيل',
    'no_lineups' || 'no_setup' => 'أضف التشكيل أولاً',
    _ => fallback,
  };
}
