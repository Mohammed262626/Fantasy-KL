import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/kamsa_top_bar.dart' show money;
import '../../core/models.dart';
import '../../core/selection_rules.dart';
import '../../core/theme.dart';
import 'pitch_providers.dart';

/// Bottom sheet with filterable player list (design/10-transfers market).
class PlayerPickerSheet extends ConsumerStatefulWidget {
  const PlayerPickerSheet({
    super.key,
    required this.squad,
    this.position,
    this.replacingPlayerId,
    this.showCount = true,
    required this.onPicked,
  });
  final List<FSquadPlayer> squad;

  /// When set (GK/DEF/MID/FWD) the list is locked to that position.
  final String? position;

  /// When set, the picker is a replacement: the outgoing player's price,
  /// position slot and club slot are freed before the budget/limits are checked.
  final String? replacingPlayerId;
  final bool showCount;
  /// Null on success, or a short Arabic reason the action was rejected.
  final Future<String?> Function(FPlayer p) onPicked;

  @override
  ConsumerState<PlayerPickerSheet> createState() => _PlayerPickerSheetState();
}

class _PlayerPickerSheetState extends ConsumerState<PlayerPickerSheet> {
  String _search = '';
  String? _teamFilter; // short code
  String _priceBand = 'all'; // all | premium | mid | budget
  String? _posFilter; // GK | DEF | MID | FWD
  String? _busyId; // player being added/replaced
  String? _actionError; // why the last attempt was rejected

  bool _owned(FPlayer p) => widget.squad.any((s) => s.playerId == p.id);
  int _posCount(String pos) => widget.squad.where((s) => s.player.position == pos).length;

  static int _posCap(String pos) => positionCap(pos);

  static String _posCountLabel(String pos) => switch (pos) {
        'GK' => '🥅',
        'DEF' => '🛡️',
        'MID' => '⚽',
        'FWD' => '🎯',
        _ => '',
      };

  bool _matches(FPlayer p) {
    if (_search.isNotEmpty && !(p.name.contains(_search) || p.teamName.contains(_search))) return false;
    if (_teamFilter != null && p.teamShort != _teamFilter) return false;
    final locked = widget.position ?? _posFilter;
    if (locked != null && p.position != locked) return false;
    switch (_priceBand) {
      case 'premium':
        return p.price >= 9;
      case 'mid':
        return p.price >= 6 && p.price < 9;
      case 'budget':
        return p.price < 6;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final players = ref.watch(playersProvider);
    final teams = players.value?.map((p) => p.teamShort).toSet().toList() ?? const [];

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.92,
      maxChildSize: 0.92,
      builder: (context, scrollCtrl) => Container(
        decoration: BoxDecoration(color: K.surface),
        child: Column(
          children: [
            // header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Text('سوق اللاعبين',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                      const Spacer(),
                      if (widget.showCount)
                        Text('${widget.squad.length}/15',
                            style: TextStyle(color: K.cyan, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  if (widget.showCount) ...[
                    const SizedBox(height: 6),
                    // wraps instead of overflowing on narrow phones
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final pos in const ['GK', 'DEF', 'MID', 'FWD'])
                          Text(
                            '${_posCountLabel(pos)} ${_posCount(pos)}/${_posCap(pos)}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: _posCount(pos) >= _posCap(pos) ? K.amber : K.textDim,
                            ),
                          ),
                        Text(
                          'المتبقي ${money(kSquadBudget - squadSpend(widget.squad))}',
                          style: TextStyle(fontSize: 10.5, color: K.textDim),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    decoration: InputDecoration(
                      hintText: 'بحث بالاسم أو الفريق / Search',
                      prefixIcon: Icon(Icons.search, color: K.textDim),
                    ),
                    onChanged: (v) => setState(() => _search = v.trim()),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final band in const [('all', 'الكل'), ('premium', '٩+ نجوم'), ('mid', 'متوسط'), ('budget', 'اقتصادي')])
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: FilterChip(
                              label: Text(band.$2),
                              selected: _priceBand == band.$1,
                              onSelected: (_) => setState(() => _priceBand = band.$1),
                            ),
                          ),
                        const SizedBox(width: 4),
                        for (final t in teams)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: FilterChip(
                              label: Text(shortForm(t)),
                              selected: _teamFilter == t,
                              onSelected: (_) => setState(() => _teamFilter = _teamFilter == t ? null : t),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // action feedback: a thin progress line while the server answers,
            // then the exact reason if it said no (instead of a snackbar hidden
            // behind this sheet)
            if (_busyId != null)
              LinearProgressIndicator(minHeight: 2, color: K.cyan, backgroundColor: K.panel),
            if (_actionError != null)
              Container(
                width: double.infinity,
                color: K.red.withValues(alpha: 0.12),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(_actionError!,
                    style: TextStyle(fontSize: 11.5, color: K.red, fontWeight: FontWeight.w700)),
              ),

            // list
            Expanded(
              child: players.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('تعذر تحميل اللاعبين', style: TextStyle(color: K.red))),
                data: (all) {
                  var list = all.where(_matches).toList();

                  return Material(
                    color: K.surface,
                    child: RefreshIndicator(
                      color: K.cyan,
                      onRefresh: () async => ref.refresh(playersProvider.future),
                      child: ListView.separated(
                        controller: scrollCtrl,
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const Divider(height: 1, indent: 16),
                        itemBuilder: (context, i) {
                          final p = list[i];
                          final owned = _owned(p);
                          final replacingId = widget.replacingPlayerId;
                          final samePos = widget.squad
                              .where((s) =>
                                  s.playerId != replacingId &&
                                  s.player.position == p.position)
                              .length;
                          final sameClub = widget.squad
                              .where((s) =>
                                  s.playerId != replacingId &&
                                  s.player.teamName == p.teamName)
                              .length;
                          final teamFull = !owned && sameClub >= kClubLimit;
                          final posFull = !owned && samePos >= _posCap(p.position);
                          final canBuy = canBuyPlayer(
                            player: p,
                            squad: widget.squad,
                            replacingPlayerId: replacingId,
                          );
                          final blocked = !owned && !canBuy;
                          final budgetShort = blocked &&
                              p.isAvailable &&
                              !teamFull &&
                              !posFull;

                          final bg = owned ? K.rowAlt : (i.isEven ? K.row : K.rowAlt);

                          Color posColor(FPlayer p) => switch (p.position) {
                                'GK' => K.amber,
                                'DEF' => K.sky,
                                'MID' => K.cyan,
                                'FWD' => K.green,
                                _ => K.textDim,
                              };

                          final busyRow = _busyId == p.id;
                          return Material(
                            color: bg,
                            child: InkWell(
                              onTap: (blocked || owned || _busyId != null)
                                  ? null
                                  : () async {
                                      final nav = Navigator.of(context);
                                      setState(() {
                                        _busyId = p.id;
                                        _actionError = null;
                                      });
                                      final err = await widget.onPicked(p);
                                      if (!mounted) return;
                                      if (err == null) {
                                        // the board owns the result now
                                        nav.pop(true);
                                        return;
                                      }
                                      setState(() {
                                        _busyId = null;
                                        _actionError = err;
                                      });
                                    },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                child: Row(
                                  children: [
                                    // position badge
                                    Container(
                                      height: 34, width: 34,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: posColor(p).withValues(alpha: 0.18),
                                        borderRadius: KRadius.sm,
                                      ),
                                      child: Text(p.positionAr,
                                          style: TextStyle(
                                            color: posColor(p),
                                            fontSize: 9.5, fontWeight: FontWeight.w800,
                                          )),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                          const SizedBox(height: 2),
                                          Row(
                                            children: [
                                              Text(shortForm(p.teamShort), style: TextStyle(color: K.cyan, fontSize: 11, fontWeight: FontWeight.w700)),
                                              const SizedBox(width: 6),
                                              Text(p.teamName, style: TextStyle(color: K.textDim, fontSize: 11)),
                                              if (teamFull) ...[
                                                const SizedBox(width: 6),
                                                Text('اكتمل', style: TextStyle(color: K.red, fontSize: 10)),
                                              ],
                                              if (!p.isAvailable) ...[
                                                const SizedBox(width: 6),
                                                Text('غير متاح', style: TextStyle(color: K.textDim, fontSize: 10)),
                                              ],
                                              if (posFull) ...[
                                                const SizedBox(width: 6),
                                                Text('مركز كامل', style: TextStyle(color: K.textDim, fontSize: 10)),
                                              ],
                                              if (budgetShort) ...[
                                                const SizedBox(width: 6),
                                                Text('الميزانية', style: TextStyle(color: K.textDim, fontSize: 10)),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(p.price.toStringAsFixed(1),
                                        style: TextStyle(color: K.primary, fontWeight: FontWeight.w800, fontSize: 15)),
                                    const SizedBox(width: 8),
                                    if (busyRow)
                                      SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: K.cyan,
                                        ),
                                      )
                                    else if (owned)
                                      Icon(Icons.check_circle, color: K.cyan, size: 20)
                                    else if (blocked)
                                      Icon(Icons.block, color: K.red, size: 18)
                                    else
                                      Icon(Icons.add_circle_outline, color: K.textDim, size: 20),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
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

  String shortForm(String s) {
    // 'B29' → '٩٢٩' readonly latin short code kept as-is
    return s;
  }
}
