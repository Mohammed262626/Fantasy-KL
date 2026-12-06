import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/player_avatar.dart';
import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import 'uni_pitch.dart';

class _Pending {
  const _Pending(this.out, this.inPlayer);
  final UniSquadPlayer out;
  final UniPlayer inPlayer;
}

/// Home > Transfers — prices + movement, staged swaps, one confirm.
class TransfersTab extends ConsumerStatefulWidget {
  const TransfersTab({super.key});

  @override
  ConsumerState<TransfersTab> createState() => _TransfersTabState();
}

class _TransfersTabState extends ConsumerState<TransfersTab> {
  final List<_Pending> _pending = [];
  bool _saving = false;
  String? _error;

  double get _netSpend => _pending.fold<double>(
      0, (s, p) => s + p.inPlayer.price - p.out.purchasePrice);

  @override
  Widget build(BuildContext context) {
    final squadAsync = ref.watch(uniSquadProvider);
    final gw = ref.watch(uniCurrentGameweekProvider).value;
    final opponents = ref.watch(uniNextOpponentsProvider).value ?? const {};
    final difficulty = ref.watch(uniClubDifficultyProvider).value ?? const {};

    return squadAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: Uni.lime),
      ),
      error: (e, _) => Center(
        child: TextButton(
          onPressed: () => ref.invalidate(uniSquadProvider),
          child: const Text('Retry'),
        ),
      ),
      data: (squad) {
        if (squad == null) return const Center(child: Text('No squad yet.'));
        final locked = gw?.isLocked ?? false;
        final pendingOut = _pending.map((p) => p.out.player.id).toSet();
        final bank = squad.bank - _netSpend;
        final free = squad.freeTransfers;
        final extra = (pendingFree(_pending.length, free));
        final cost = extra * 4;

        // keep pending pairs whose OUT is still in the squad
        final squadIds = squad.players.map((p) => p.player.id).toSet();
        final validPending =
            _pending.where((p) => squadIds.contains(p.out.player.id)).toList();
        if (validPending.length != _pending.length) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              setState(() {
                _pending
                  ..clear()
                  ..addAll(validPending);
              });
            }
          });
        }

        return Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(top: 2, bottom: 12),
                children: [
                  if (locked)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Uni.amber.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Uni.amber.withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.lock_clock, size: 16, color: Uni.amber),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                'Deadline passed — transfers are disabled until the next gameweek opens.',
                                style: Uni.body(11, color: Uni.amber),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  UniPitch(
                    squad: squad,
                    mode: PitchMode.price,
                    opponents: opponents,
                    difficulty: difficulty,
                    pendingOut: pendingOut,
                    onTap: locked
                        ? null
                        : (sp) => _openActions(context, squad, sp),
                  ),
                  if (_pending.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _pendingList(),
                  ],
                ],
              ),
            ),
            _panel(bank: bank, free: free, cost: cost, gw: gw, locked: locked),
          ],
        );
      },
    );
  }

  static int pendingFree(int count, int free) =>
      count > free ? count - free : 0;

  // --------------------------------------------------------------- actions

  Future<void> _openActions(
    BuildContext context,
    UniSquad squad,
    UniSquadPlayer sp,
  ) async {
    final existing = _pending.indexWhere((p) => p.out.player.id == sp.player.id);
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Uni.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 38,
                    decoration: BoxDecoration(
                      color: sp.player.club?.color ?? Uni.green,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sp.player.name, style: Uni.title(16)),
                        Text(
                          '${sp.player.position} · ${sp.player.club?.name ?? ''} · £${sp.player.price.toStringAsFixed(1)}m',
                          style: Uni.body(11, color: Uni.dim),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            if (existing >= 0)
              ListTile(
                dense: true,
                leading: const Icon(Icons.undo, size: 20, color: Uni.red),
                title: Text('Cancel pending transfer',
                    style: Uni.body(13, color: Uni.red)),
                onTap: () => Navigator.of(ctx).pop('cancel'),
              )
            else
              ListTile(
                dense: true,
                leading: const Icon(Icons.swap_horiz, size: 20, color: Uni.lime),
                title: Text('Transfer out', style: Uni.body(13)),
                onTap: () => Navigator.of(ctx).pop('out'),
              ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.info_outline, size: 20, color: Uni.dim),
              title: Text('Player info', style: Uni.body(13)),
              onTap: () => Navigator.of(ctx).pop('info'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (action == null || !mounted) return;
    if (action == 'cancel') {
      setState(() => _pending.removeAt(existing));
      return;
    }
    if (action == 'info') {
      if (mounted) _snack('${sp.player.name} · ${sp.player.club?.name ?? ''}');
      return;
    }
    if (action == 'out') {
      if (!context.mounted) return;
      await _pickReplacement(context, squad, sp);
    }
  }

  Future<void> _pickReplacement(
    BuildContext context,
    UniSquad squad,
    UniSquadPlayer out,
  ) async {
    final squadIds = squad.players.map((p) => p.player.id).toSet();
    final pendingIn = _pending.map((p) => p.inPlayer.id).toSet();
    final maxPrice = squad.bank - _netSpend + out.purchasePrice;

    // club counts after all pending moves, with `out` already sold
    final counts = <String, int>{};
    final pendingOut = _pending.map((p) => p.out.player.id).toSet();
    for (final p in squad.players) {
      if (pendingOut.contains(p.player.id) || p.player.id == out.player.id) {
        continue;
      }
      counts[p.player.clubId] = (counts[p.player.clubId] ?? 0) + 1;
    }
    for (final p in _pending) {
      counts[p.inPlayer.clubId] = (counts[p.inPlayer.clubId] ?? 0) + 1;
    }

    final players = ref.read(uniPlayersProvider).value ?? const <UniPlayer>[];
    final candidates = players.where((p) {
      if (p.position != out.player.position) return false;
      if (squadIds.contains(p.id) || pendingIn.contains(p.id)) return false;
      if (p.price > maxPrice + 0.001) return false;
      if ((counts[p.clubId] ?? 0) >= 4) return false;
      return true;
    }).toList()
      ..sort((a, b) => b.price.compareTo(a.price));

    if (candidates.isEmpty) {
      _snack('No affordable ${out.player.position} is available right now.');
      return;
    }

    final choice = await showModalBottomSheet<UniPlayer>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Uni.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _PickerSheet(
        title: 'Replace ${out.player.name}',
        subtitle: '${out.player.position} only',
        players: candidates,
      ),
    );

    if (choice == null || !mounted) return;
    setState(() {
      _pending.add(_Pending(out, choice));
      _error = null;
    });
  }

  // --------------------------------------------------------------- pending

  Widget _pendingList() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: Uni.card(),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: const BoxDecoration(
                color: Uni.surface2,
                border: Border(bottom: BorderSide(color: Uni.line)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.swap_horiz, size: 16, color: Uni.lime),
                  const SizedBox(width: 6),
                  Text('Pending transfers', style: Uni.title(12.5)),
                  const Spacer(),
                  Text('${_pending.length}', style: Uni.num(12, color: Uni.lime)),
                ],
              ),
            ),
            for (var i = 0; i < _pending.length; i++) ...[
              if (i > 0) const Divider(),
              _pendingRow(_pending[i], i),
            ],
          ],
        ),
      ),
    );
  }

  Widget _pendingRow(_Pending p, int index) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.arrow_downward,
                        size: 12, color: Uni.red),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(p.out.player.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Uni.body(11.5)),
                    ),
                    Text('£${p.out.purchasePrice.toStringAsFixed(1)}',
                        style: Uni.num(10.5, color: Uni.dim)),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    const Icon(Icons.arrow_upward, size: 12, color: Uni.green),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(p.inPlayer.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Uni.body(11.5, color: Uni.lime)),
                    ),
                    Text('£${p.inPlayer.price.toStringAsFixed(1)}',
                        style: Uni.num(10.5, color: Uni.lime)),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove',
            onPressed: () => setState(() => _pending.removeAt(index)),
            icon: const Icon(Icons.close, size: 17, color: Uni.faint),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------- panel

  Widget _panel({
    required double bank,
    required int free,
    required int cost,
    required UniGameweek? gw,
    required bool locked,
  }) {
    final enabled =
        !locked && !_saving && _pending.isNotEmpty && bank >= -0.001;

    return Container(
      decoration: const BoxDecoration(
        color: Uni.surface,
        border: Border(top: BorderSide(color: Uni.line)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_error != null) ...[
              Row(
                children: [
                  const Icon(Icons.error_outline, size: 14, color: Uni.red),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(_error!, style: Uni.body(10.5, color: Uni.red)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
            Row(
              children: [
                _cell('FREE', '$free'),
                _cell('COST', '-$cost', color: cost > 0 ? Uni.red : Uni.text),
                _cell('BANK', '£${bank.toStringAsFixed(1)}',
                    color: bank < 0 ? Uni.red : Uni.lime),
                _cell(
                  'DEADLINE',
                  gw == null ? '—' : _deadline(gw.deadline),
                  small: true,
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: enabled ? () => _confirm(bank) : null,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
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
                        locked
                            ? 'Deadline passed'
                            : _pending.isEmpty
                                ? 'Stage a transfer first'
                                : 'Confirm ${_pending.length} transfer${_pending.length == 1 ? '' : 's'}',
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cell(String label, String value, {Color? color, bool small = false}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Uni.num(7.5, color: Uni.faint)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                maxLines: 1,
                style: Uni.num(small ? 9 : 12,
                    color: color ?? Uni.text,
                    weight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Future<void> _confirm(double bank) async {
    if (_saving) return;
    if (bank < -0.001) {
      setState(() => _error = 'Pending deals exceed your bank.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final squad = await ref.read(uniSquadProvider.future);
      await Supabase.instance.client.rpc('uni_apply_transfers', params: {
        'p_out': _pending.map((p) => p.out.player.id).toList(),
        'p_in': _pending.map((p) => p.inPlayer.id).toList(),
      });
      if (!mounted) return;
      setState(() => _pending.clear());
      ref.invalidate(uniSquadProvider);
      if (squad != null) ref.invalidate(uniTransfersProvider);
      await ref.read(uniSquadProvider.future);
      if (mounted) _snack('Transfers confirmed.');
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = _friendly(e.message));
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not confirm the transfers.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static String _friendly(String raw) => switch (raw) {
        'deadline_passed' => 'The deadline has passed.',
        'over_budget' => 'Deals exceed your bank.',
        'max_4_per_club' => 'Max 4 players from one club.',
        'max_3_per_club' => 'Max 4 players from one club.',
        'position_mismatch' => 'Replacement must play the same position.',
        'player_already_owned' => 'That player is already in your squad.',
        _ => 'Could not confirm the transfers ($raw).',
      };

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 3)),
    );
  }

  static String _deadline(DateTime d) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '${days[d.weekday - 1]} ${d.day} ${months[d.month - 1]} · $h:$m ${d.hour >= 12 ? 'PM' : 'AM'}';
  }
}

class _PickerSheet extends StatefulWidget {
  const _PickerSheet({
    required this.title,
    required this.subtitle,
    required this.players,
  });

  final String title;
  final String subtitle;
  final List<UniPlayer> players;

  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  String? _club;

  @override
  Widget build(BuildContext context) {
    final clubs = <String>{
      for (final p in widget.players) p.club?.name ?? '',
    }.where((e) => e.isNotEmpty).toList()
      ..sort();
    final list = widget.players
        .where((p) => _club == null || p.club?.name == _club)
        .toList();

    return FractionallySizedBox(
      heightFactor: 0.78,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 9, bottom: 8),
              decoration: BoxDecoration(
                color: Uni.faint,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title, style: Uni.title(16)),
                        Text(widget.subtitle, style: Uni.body(10.5, color: Uni.dim)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: Uni.lime.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Uni.lime.withValues(alpha: 0.4)),
                    ),
                    child: Text('${list.length}', style: Uni.num(10, color: Uni.lime)),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 32,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                children: [
                  _chip('All clubs', null),
                  for (final c in clubs) _chip(c, c),
                ],
              ),
            ),
            const SizedBox(height: 6),
            const Divider(),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, i) {
                  final p = list[i];
                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => Navigator.of(context).pop(p),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(9, 8, 12, 8),
                        decoration: Uni.card(color: Uni.surface2, radius: BorderRadius.circular(10)),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 30,
                              height: 34,
                              child: CustomPaint(
                                painter: JerseyPainter(
                                  color: p.club?.color ?? Uni.green,
                                  number: _digits(p.club?.shortName),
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
                                      style: Uni.title(12)),
                                  Text(
                                    '${p.position} · ${p.club?.name ?? ''}',
                                    style: Uni.body(9.5, color: Uni.dim),
                                  ),
                                ],
                              ),
                            ),
                            Text('£${p.price.toStringAsFixed(1)}m',
                                style: Uni.num(11, color: Uni.lime)),
                            const SizedBox(width: 4),
                            const Icon(Icons.add_circle_outline,
                                size: 18, color: Uni.lime),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, String? value) {
    final active = _club == value;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 7),
      child: GestureDetector(
        onTap: () => setState(() => _club = value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: active ? Uni.lime.withValues(alpha: 0.14) : Uni.surface2,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
                color: active ? Uni.lime.withValues(alpha: 0.6) : Uni.line),
          ),
          child: Text(label,
              style: Uni.body(10,
                  color: active ? Uni.lime : Uni.dim,
                  weight: FontWeight.w600)),
        ),
      ),
    );
  }

  static String? _digits(String? short) {
    if (short == null || short.isEmpty) return null;
    return RegExp(r'(\d+)').firstMatch(short)?.group(1);
  }
}