import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/player_avatar.dart';
import '../models.dart';
import '../providers.dart';
import '../theme.dart';

/// Screen 1 — first-time Squad Selection.
///
/// 100.0m budget · 15 players · 2 GK / 5 DEF / 5 MID / 3 FWD · max 3 per club.
/// Picks are staged locally, validated here, then written atomically by the
/// `uni_create_squad` RPC. No captain, no points, no transfers on this screen.
class SquadScreen extends ConsumerStatefulWidget {
  const SquadScreen({super.key});

  @override
  ConsumerState<SquadScreen> createState() => _SquadScreenState();
}

class _SquadScreenState extends ConsumerState<SquadScreen> {
  static const _quota = {'GK': 2, 'DEF': 5, 'MID': 5, 'FWD': 3};
  static const _starterQuota = {'GK': 1, 'DEF': 4, 'MID': 4, 'FWD': 2};
  static const _positions = ['GK', 'DEF', 'MID', 'FWD'];
  static const _budget = 100.0;

  final List<UniPlayer> _picked = [];
  String _pos = 'ALL';
  String? _club;
  bool _saving = false;
  String? _error;

  int _count(String pos) => _picked.where((p) => p.position == pos).length;

  double get _spent => _picked.fold<double>(0, (s, p) => s + p.price);

  double get _bank => _budget - _spent;

  bool get _complete => _picked.length == 15;

  bool get _valid =>
      _complete &&
      _positions.every((p) => _count(p) == _quota[p]) &&
      _spent <= _budget + 0.001;

  List<UniPlayer> _of(String pos) =>
      _picked.where((p) => p.position == pos).toList();
  List<UniPlayer> _starters(String pos) =>
      _of(pos).take(_starterQuota[pos]!).toList();
  List<UniPlayer> _bench(String pos) =>
      _of(pos).skip(_starterQuota[pos]!).toList();

  String get _teamName => ref.read(uniTeamNameProvider);

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
    );
  }

  void _toggle(UniPlayer p) {
    final existing = _picked.indexWhere((e) => e.id == p.id);
    if (existing >= 0) {
      setState(() {
        _picked.removeAt(existing);
        _error = null;
      });
      return;
    }

    if (_picked.length >= 15) return _toast('Squad is full — remove someone first.');
    if (_count(p.position) >= _quota[p.position]!) {
      return _toast('You already have ${_quota[p.position]} ${p.position} players.');
    }
    final fromClub = _picked.where((e) => e.clubId == p.clubId).length;
    if (fromClub >= 3) {
      return _toast('Max 3 players from one club.');
    }
    if (_spent + p.price > _budget + 0.001) {
      return _toast('That would take you over the 100.0m budget.');
    }

    setState(() {
      _picked.add(p);
      _error = null;
    });
  }

  Future<void> _confirm() async {
    if (!_valid || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    final starters = [
      for (final pos in _positions) ..._starters(pos).map((p) => p.id),
    ];
    final bench = [
      for (final pos in _positions) ..._bench(pos).map((p) => p.id),
    ];

    try {
      await Supabase.instance.client.rpc('uni_create_squad', params: {
        'p_name': _teamName,
        'p_all': _picked.map((p) => p.id).toList(),
        'p_starters': starters,
        'p_bench': bench,
      });
      ref.invalidate(uniSquadProvider);
      await ref.read(uniSquadProvider.future);
      if (mounted) context.go('/');
    } on PostgrestException catch (e) {
      if (mounted) {
        setState(() => _error = _friendly(e.message));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save the squad. Check your connection.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _friendly(String raw) => switch (raw) {
        'squad_exists' => 'You already have a squad.',
        'over_budget' => 'Squad exceeds the 100.0m budget.',
        'max_3_per_club' => 'Max 3 players from one club.',
        'invalid_formation' => 'Starters must line up 1-4-4-2.',
        'invalid_bench' => 'Bench needs one GK, DEF, MID and FWD.',
        _ => 'Could not save the squad ($raw).',
      };

  Future<void> _logout() async {
    await Supabase.instance.client.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final playersAsync = ref.watch(uniPlayersProvider);

    return Scaffold(
      backgroundColor: Uni.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _header(),
            Expanded(
              child: playersAsync.when(
                loading: () => const Center(
                  child: CircularProgressIndicator(color: Uni.lime),
                ),
                error: (e, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_rounded,
                            size: 34, color: Uni.dim),
                        const SizedBox(height: 10),
                        Text('Could not load the player market.',
                            textAlign: TextAlign.center, style: Uni.body(12.5)),
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: () => ref.invalidate(uniPlayersProvider),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
                data: _body,
              ),
            ),
            _confirmBar(),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ header

  Widget _header() {
    final progress = (_spent / _budget).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Squad Selection', style: Uni.title(20)),
                    Text('One time only · $_teamName',
                        style: Uni.body(10.5, color: Uni.dim)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Sign out',
                onPressed: _logout,
                icon: const Icon(Icons.logout, size: 20, color: Uni.dim),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: Uni.card(color: Uni.surface2),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('£${_bank.toStringAsFixed(1)}m',
                                style: Uni.num(17,
                                    color: _bank < 0 ? Uni.red : Uni.lime,
                                    weight: FontWeight.w800)),
                            const SizedBox(width: 6),
                            Text('left', style: Uni.body(10.5, color: Uni.dim)),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: FittedBox(
                        alignment: Alignment.centerRight,
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('${_picked.length}/15',
                                style: Uni.num(13, color: Uni.text)),
                            const SizedBox(width: 5),
                            Text('players',
                                style: Uni.body(10, color: Uni.dim)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    backgroundColor: Uni.line,
                    valueColor: AlwaysStoppedAnimation(
                      _bank < 0 ? Uni.red : Uni.lime,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------- body

  Widget _body(List<UniPlayer> players) {
    final clubNames = <String>{
      for (final p in players)
        if (p.club != null) p.club!.name,
    }.toList()
      ..sort();

    final market = players.where((p) {
      if (_pos != 'ALL' && p.position != _pos) return false;
      if (_club != null && p.club?.name != _club) return false;
      return true;
    }).toList()
      ..sort((a, b) {
        final byPos = _posOrder(a.position).compareTo(_posOrder(b.position));
        if (byPos != 0) return byPos;
        return b.price.compareTo(a.price);
      });

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _pitchPreview()),
        SliverToBoxAdapter(child: _filters(clubNames)),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: [
                Text('Player market', style: Uni.title(14)),
                const Spacer(),
                Text('${market.length} shown',
                    style: Uni.body(10.5, color: Uni.dim)),
              ],
            ),
          ),
        ),
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, i) {
              final p = market[i];
              return Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, i == market.length - 1 ? 18 : 7),
                child: _playerRow(p),
              );
            },
            childCount: market.length,
          ),
        ),
      ],
    );
  }

  static int _posOrder(String pos) => switch (pos) {
        'GK' => 0,
        'DEF' => 1,
        'MID' => 2,
        'FWD' => 3,
        _ => 4,
      };

  // ------------------------------------------------------------------- pitch

  Widget _pitchPreview() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Container(
        height: 286,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Uni.line),
        ),
        child: CustomPaint(
          painter: _PitchPainter(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _row('GK', _starters('GK'), _starterQuota['GK']!),
                _row('DEF', _starters('DEF'), _starterQuota['DEF']!),
                _row('MID', _starters('MID'), _starterQuota['MID']!),
                _row('FWD', _starters('FWD'), _starterQuota['FWD']!),
                Container(
                  padding: const EdgeInsets.only(top: 5),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                          color: Colors.white.withValues(alpha: 0.22)),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (final pos in _positions)
                        _benchTile(pos, _bench(pos).firstOrNull),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(String pos, List<UniPlayer> players, int slots) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (var i = 0; i < slots; i++)
          _pitchTile(players.elementAtOrNull(i), pos),
      ],
    );
  }

  Widget _pitchTile(UniPlayer? p, String pos) {
    if (p == null) {
      return Container(
        width: 50,
        height: 46,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.add, size: 14, color: Colors.white70),
            Text(pos,
                style: Uni.num(7.5, color: Colors.white70)),
          ],
        ),
      );
    }
    final color = p.club?.color ?? Uni.green;
    return SizedBox(
      width: 50,
      child: Column(
        children: [
          SizedBox(
            width: 32,
            height: 32,
            child: CustomPaint(
              painter: JerseyPainter(
                color: color,
                number: _kitNumber(p.club?.shortName),
                numberColor: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Container(
            width: 50,
            padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
            decoration: BoxDecoration(
              color: const Color(0xE6141414),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              _shortName(p.name),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Uni.body(7.5, color: Colors.white, weight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _benchTile(String pos, UniPlayer? p) {
    final color = p?.club?.color ?? Colors.white.withValues(alpha: 0.2);
    return Column(
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: p == null ? Colors.black.withValues(alpha: 0.18) : color,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
          ),
          child: p == null
              ? Text(pos,
                  style: Uni.num(7, color: Colors.white.withValues(alpha: 0.65)))
              : Icon(Icons.person, size: 14, color: Colors.white),
        ),
        const SizedBox(height: 2),
        SizedBox(
          width: 56,
          child: Text(
            p == null ? 'SUB $pos' : _shortName(p.name),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Uni.body(7, color: Colors.white.withValues(alpha: 0.75)),
          ),
        ),
      ],
    );
  }

  String _shortName(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first;
    return parts.last;
  }

  static String? _kitNumber(String? short) {
    if (short == null || short.isEmpty) return null;
    return RegExp(r'(\d+)').firstMatch(short)?.group(1);
  }

  // ----------------------------------------------------------------- filters

  Widget _filters(List<String> clubNames) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Uni.surface2,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: Uni.line),
            ),
            child: Row(
              children: [
                for (final pos in ['ALL', ..._positions])
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _pos = pos),
                      behavior: HitTestBehavior.opaque,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 170),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _pos == pos ? Uni.lime : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          pos == 'ALL' ? 'ALL' : pos,
                          style: Uni.title(10.5,
                              color: _pos == pos
                                  ? const Color(0xFF10170D)
                                  : Uni.dim),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _clubChip('All clubs', null),
              for (final c in clubNames) _clubChip(c, c),
            ],
          ),
        ),
      ],
    );
  }

  Widget _clubChip(String label, String? value) {
    final active = _club == value;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 7),
      child: GestureDetector(
        onTap: () => setState(() => _club = value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: active ? Uni.lime.withValues(alpha: 0.14) : Uni.surface2,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
                color: active ? Uni.lime.withValues(alpha: 0.6) : Uni.line),
          ),
          child: Text(label,
              style: Uni.body(10.5,
                  color: active ? Uni.lime : Uni.dim,
                  weight: FontWeight.w600)),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------- rows

  Widget _playerRow(UniPlayer p) {
    final picked = _picked.any((e) => e.id == p.id);
    final club = p.club;
    final color = club?.color ?? Uni.green;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _toggle(p),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
          decoration: BoxDecoration(
            color: picked ? Uni.lime.withValues(alpha: 0.07) : Uni.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: picked ? Uni.lime.withValues(alpha: 0.5) : Uni.line),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 34,
                height: 38,
                child: CustomPaint(
                  painter: JerseyPainter(
                    color: color,
                    number: _kitNumber(club?.shortName),
                    numberColor: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Uni.title(12.5)),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: _posColor(p.position).withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text(p.position,
                              style: Uni.num(8,
                                  color: _posColor(p.position),
                                  weight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            club == null
                                ? ''
                                : '${club.shortName} · ${club.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Uni.body(9.5, color: Uni.dim),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('£${p.price.toStringAsFixed(1)}m',
                      style: Uni.num(11.5, weight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(picked ? 'PICKED' : 'ADD',
                      style: Uni.num(7.5,
                          color: picked ? Uni.lime : Uni.faint,
                          weight: FontWeight.w700)),
                ],
              ),
              const SizedBox(width: 6),
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: picked ? Uni.lime : Uni.surface3,
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: picked ? Uni.lime : Uni.line, width: 1),
                ),
                child: Icon(picked ? Icons.check : Icons.add,
                    size: 15,
                    color: picked ? const Color(0xFF10170D) : Uni.dim),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Color _posColor(String pos) => switch (pos) {
        'GK' => Uni.gold,
        'DEF' => Uni.blue,
        'MID' => Uni.green,
        'FWD' => Uni.red,
        _ => Uni.dim,
      };

  // ------------------------------------------------------------- confirm bar

  Widget _confirmBar() {
    return Container(
      decoration: const BoxDecoration(
        color: Uni.surface,
        border: Border(top: BorderSide(color: Uni.line)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_error != null) ...[
              Row(
                children: [
                  const Icon(Icons.error_outline, size: 15, color: Uni.red),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(_error!,
                        style: Uni.body(10.5, color: Uni.red)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('BANK', style: Uni.num(8, color: Uni.faint)),
                    Text('£${_bank.toStringAsFixed(1)}m',
                        style: Uni.num(15,
                            color: _bank < 0 ? Uni.red : Uni.lime,
                            weight: FontWeight.w800)),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: FilledButton(
                    onPressed: _valid && !_saving ? _confirm : null,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFF10170D),
                            ),
                          )
                        : Text(
                            _valid
                                ? 'Confirm squad'
                                : _complete
                                    ? 'Check positions'
                                    : '${15 - _picked.length} players to go',
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Uni.pitch1, Uni.pitch2],
      ).createShader(rect);
    canvas.drawRect(rect, bg);

    // mowing stripes
    final stripe = Paint()..color = Colors.white.withValues(alpha: 0.035);
    const band = 34.0;
    var y = 0.0;
    var light = true;
    while (y < size.height) {
      if (light) {
        canvas.drawRect(
            Offset(0, y) & Size(size.width, band.clamp(0, size.height - y)), stripe);
      }
      y += band;
      light = !light;
    }

    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          rect.deflate(6), const Radius.circular(10)),
      line,
    );
    canvas.drawLine(
        Offset(6, size.height * 0.5),
        Offset(size.width - 6, size.height * 0.5),
        line);
    canvas.drawCircle(
        Offset(size.width / 2, size.height * 0.5), 34, line);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}