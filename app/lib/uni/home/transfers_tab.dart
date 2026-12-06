import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import 'replacement_screen.dart';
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
              child: LayoutBuilder(
                builder: (context, box) {
                  final pitchHeight = box.maxHeight -
                      16 -
                      (locked ? 58 : 0) -
                      (_pending.isNotEmpty ? 150 : 0);
                  return ListView(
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
                    pendingOut: pendingOut,
                    allPlayers: true,
                    showBench: false,
                    availableHeight: pitchHeight,
                    onTap: locked
                        ? null
                        : (sp) => _pickReplacement(context, squad, sp),
                  ),
                  if (_pending.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _pendingList(),
                  ],
                ],
              );
                },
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

  Future<void> _pickReplacement(
    BuildContext context,
    UniSquad squad,
    UniSquadPlayer out,
  ) async {
    if (_pending.any((p) => p.out.player.id == out.player.id)) {
      _snack('That transfer is already staged — undo it below.');
      return;
    }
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

    final choice = await Navigator.of(context).push<UniPlayer>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ReplacementScreen(
          out: out,
          ownedIds: {...squadIds, ...pendingIn},
          maxPrice: maxPrice,
          clubCounts: counts,
        ),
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
    if (_saving || _pending.isEmpty) return;
    if (bank < -0.001) {
      setState(() => _error = 'Pending deals exceed your bank.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      // Re-check the clock: the deadline may have passed while the manager
      // was browsing replacements.
      ref.invalidate(uniCurrentGameweekProvider);
      final fresh = await ref.read(uniCurrentGameweekProvider.future);
      if (fresh != null && fresh.isLocked) {
        if (mounted) {
          setState(() {
            _error = 'The deadline has passed — these transfers were not saved.';
            _saving = false;
          });
        }
        return;
      }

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
      if (mounted) {
        setState(() => _error = 'Could not confirm the transfers. Check your connection.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static String _friendly(String raw) => switch (raw) {
        'deadline_passed' => 'The deadline has passed.',
        'no_squad' => 'No squad found. Reload and try again.',
        'over_budget' => 'Deals exceed your bank.',
        'max_4_per_club' => 'Max 4 players from one club.',
        'max_3_per_club' => 'Max 4 players from one club.',
        'position_mismatch' => 'Replacement must play the same position.',
        'player_already_owned' => 'That player is already in your squad.',
        'invalid_player_out' => 'A player you are selling is no longer in your squad.',
        'invalid_player_in' => 'A replacement is no longer available.',
        'duplicate_player' => 'The same player appears twice in the deal.',
        'transfer_shape' => 'Sell one player for each replacement.',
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
