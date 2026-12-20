import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';
import '../../l10n/app_strings.dart';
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
  String? _squadId;

  double get _netSpend => _pending.fold<double>(
    0,
    (s, p) => s + p.inPlayer.price - p.out.purchasePrice,
  );

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final squadAsync = ref.watch(uniSquadProvider);
    final gw = ref.watch(uniCurrentGameweekProvider).value;
    final clubLimits =
        ref.watch(uniClubLimitsProvider).value ?? const <String, int>{};

    return squadAsync.when(
      loading: () =>
          Center(child: CircularProgressIndicator(color: Uni.accent)),
      error: (e, _) => Center(
        child: TextButton(
          onPressed: () => ref.invalidate(uniSquadProvider),
          child: Text(s.t('Retry')),
        ),
      ),
      data: (squad) {
        if (squad == null) return Center(child: Text(s.t('No squad yet.')));
        // A different manager's squad: drop any staged deals from the previous
        // account so they can never appear under the new one.
        if (_squadId != null && _squadId != squad.id) {
          _pending.clear();
        }
        _squadId = squad.id;
        final locked = gw?.isLocked ?? false;
        final pendingOut = _pending.map((p) => p.out.player.id).toSet();
        final bank = squad.bank - _netSpend;
        final free = squad.freeTransfers;
        final extra = (pendingFree(_pending.length, free));
        final cost = extra * 4;

        // keep pending pairs whose OUT is still in the squad
        final squadIds = squad.players.map((p) => p.player.id).toSet();
        final validPending = _pending
            .where((p) => squadIds.contains(p.out.player.id))
            .toList();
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
                  final pitchHeight =
                      box.maxHeight -
                      16 -
                      26 - // gameweek header
                      (locked ? 58 : 0) -
                      (_pending.isNotEmpty ? 150 : 0);
                  return ListView(
                    padding: const EdgeInsets.only(top: 2, bottom: 12),
                    children: [
                      if (gw != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                          child: _gwLabel(s, gw),
                        ),
                      if (locked)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Uni.amber.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Uni.amber.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.lock_clock,
                                  size: 16,
                                  color: Uni.amber,
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    s.t(
                                      'Deadline passed — transfers are disabled until the next gameweek opens.',
                                    ),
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
                            : (sp) => _pickReplacement(
                                context,
                                squad,
                                sp,
                                clubLimits,
                              ),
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
    Map<String, int> clubLimits,
  ) async {
    if (_pending.any((p) => p.out.player.id == out.player.id)) {
      _snack(_t('That transfer is already staged — undo it below.'));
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
          clubLimits: clubLimits,
        ),
      ),
    );

    if (choice == null || !mounted) return;
    setState(() {
      _pending.add(_Pending(out, choice));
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
              decoration: BoxDecoration(
                color: Uni.surface2,
                border: Border(bottom: BorderSide(color: Uni.line)),
              ),
              child: Row(
                children: [
                  Icon(Icons.swap_horiz, size: 16, color: Uni.accent),
                  const SizedBox(width: 6),
                  Text(_t('Pending transfers'), style: Uni.title(12.5)),
                  const Spacer(),
                  Text(
                    '${_pending.length}',
                    style: Uni.num(12, color: Uni.accent),
                  ),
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
                    Icon(Icons.arrow_downward, size: 12, color: Uni.warn),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        p.out.player.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Uni.body(11.5),
                      ),
                    ),
                    Text(
                      '£${p.out.purchasePrice.toStringAsFixed(1)}',
                      style: Uni.num(10.5, color: Uni.dim),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Icon(Icons.arrow_upward, size: 12, color: Uni.green),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        p.inPlayer.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Uni.body(11.5, color: Uni.accent),
                      ),
                    ),
                    Text(
                      '£${p.inPlayer.price.toStringAsFixed(1)}',
                      style: Uni.num(10.5, color: Uni.accent),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: _t('Remove'),
            onPressed: () => setState(() => _pending.removeAt(index)),
            icon: Icon(Icons.close, size: 17, color: Uni.faint),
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
      decoration: BoxDecoration(
        color: Uni.surface,
        border: Border(top: BorderSide(color: Uni.line)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                _cell(_t('FREE'), '$free'),
                _cell(
                  _t('COST'),
                  '-$cost',
                  color: cost > 0 ? Uni.warn : Uni.text,
                ),
                _cell(
                  _t('BANK'),
                  '£${bank.toStringAsFixed(1)}',
                  color: bank < 0 ? Uni.warn : Uni.accent,
                ),
                _cell(
                  _t('DEADLINE'),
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
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Uni.onAccent,
                        ),
                      )
                    : Text(
                        locked
                            ? _t('Deadline passed')
                            : _pending.isEmpty
                            ? _t('Stage a transfer first')
                            : _pending.length == 1
                            ? _t('Confirm 1 transfer')
                            : '${_t('Confirm')} ${_pending.length} ${_t('transfers')}',
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _gwLabel(AppStrings s, UniGameweek gw) {
    final isOpen = gw.isNextWindow;
    final color = gw.isFinished
        ? Uni.faint
        : gw.isLive
        ? Uni.amber
        : isOpen
        ? Uni.accent
        : Uni.warn;
    final label = gw.isFinished
        ? s.t('Finished')
        : gw.isLive
        ? s.t('Live')
        : isOpen
        ? s.t('Open window')
        : s.t('Locked');
    return Row(
      children: [
        Flexible(
          child: Text(
            '${s.t('Gameweek')} ${gw.number}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Uni.num(11, color: Uni.faint),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Text(label, style: Uni.num(7.5, color: color)),
        ),
        const Spacer(),
        if (isOpen)
          Flexible(
            child: Text(
              s.t('Next gameweek'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: Uni.body(9.5, color: Uni.faint),
            ),
          ),
      ],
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
            child: Text(
              value,
              maxLines: 1,
              style: Uni.num(
                small ? 9 : 12,
                color: color ?? Uni.text,
                weight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirm(double bank) async {
    if (_saving || _pending.isEmpty) return;
    if (bank < -0.001) {
      showUniToast(context, _t('Pending deals exceed your bank.'), error: true);
      return;
    }
    setState(() {
      _saving = true;
    });
    try {
      // Re-check the clock: the deadline may have passed while the manager
      // was browsing replacements.
      ref.invalidate(uniCurrentGameweekProvider);
      final fresh = await ref.read(uniCurrentGameweekProvider.future);
      if (fresh != null && fresh.isLocked) {
        if (mounted) {
          setState(() => _saving = false);
          showUniToast(
            context,
            _t('The deadline has passed — these transfers were not saved.'),
            error: true,
          );
        }
        return;
      }

      final squad = await ref.read(uniSquadProvider.future);
      await Supabase.instance.client.rpc(
        'uni_apply_transfers',
        params: {
          'p_out': _pending.map((p) => p.out.player.id).toList(),
          'p_in': _pending.map((p) => p.inPlayer.id).toList(),
        },
      );
      if (!mounted) return;
      setState(() => _pending.clear());
      ref.invalidate(uniSquadProvider);
      if (squad != null) ref.invalidate(uniTransfersProvider);
      await ref.read(uniSquadProvider.future);
      if (mounted) _snack(_t('Transfers confirmed.'));
    } on PostgrestException catch (e) {
      if (mounted) {
        showUniToast(context, _friendly(_t, e.message), error: true);
      }
    } catch (_) {
      if (mounted) {
        showUniToast(
          context,
          _t('Could not confirm the transfers. Check your connection.'),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static String _friendly(String Function(String) t, String raw) =>
      switch (raw) {
        'deadline_passed' => t('The deadline has passed.'),
        'no_squad' => t('No squad found. Reload and try again.'),
        'over_budget' => t('Deals exceed your bank.'),
        'max_4_per_club' => t('Max 4 players from one club.'),
        'max_6_per_club' => t('Max 6 players from one club.'),
        'max_3_per_club' => t('Max 4 players from one club.'),
        'position_mismatch' => t('Replacement must play the same position.'),
        'player_already_owned' => t('That player is already in your squad.'),
        'invalid_player_out' => t(
          'A player you are selling is no longer in your squad.',
        ),
        'invalid_player_in' => t('A replacement is no longer available.'),
        'duplicate_player' => t('The same player appears twice in the deal.'),
        'transfer_shape' => t('Sell one player for each replacement.'),
        // Never surface the raw database message to the manager.
        _ => t('Something went wrong. Please try again.'),
      };

  String _t(String key) => AppStrings.of(context).t(key);

  void _snack(String text) => showUniToast(context, text);

  static String _deadline(DateTime d) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '${days[d.weekday - 1]} ${d.day} ${months[d.month - 1]} · $h:$m ${d.hour >= 12 ? 'PM' : 'AM'}';
  }
}
