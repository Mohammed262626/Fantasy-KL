import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/player_avatar.dart';
import '../../l10n/app_strings.dart';
import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

enum _Sort {
  price('Price'),
  points('Total points'),
  goals('Goals'),
  assists('Assists'),
  cleanSheets('Clean sheets'),
  form('Form'),
  selected('Selected %');

  const _Sort(this.label);
  final String label;
}

/// Full-screen replacement picker.
///
/// Lists the market (same position by default) with search, position, batch and
/// price filters plus sorting. Comes back with an [UniPlayer] or null.
class ReplacementScreen extends ConsumerStatefulWidget {
  const ReplacementScreen({
    super.key,
    required this.out,
    required this.ownedIds,
    required this.maxPrice,
    required this.clubCounts,
    required this.clubLimits,
  });

  final UniSquadPlayer out;
  final Set<String> ownedIds;
  final double maxPrice;

  /// Club counts after every staged move, with [out] already sold.
  final Map<String, int> clubCounts;

  /// Server-computed per-club caps (4 normally, 6 for finalists in the final).
  final Map<String, int> clubLimits;

  @override
  ConsumerState<ReplacementScreen> createState() => _ReplacementScreenState();
}

class _ReplacementScreenState extends ConsumerState<ReplacementScreen> {
  final _search = TextEditingController();
  late String _position = widget.out.player.position;
  final Set<String> _batches = {};
  _Sort _sort = _Sort.price;
  RangeValues? _range;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final playersAsync = ref.watch(uniPlayersProvider);
    final totals =
        ref.watch(uniPlayerTotalsProvider).value ??
            const <String, UniPlayerTotals>{};
    final ownership = ref.watch(uniOwnershipProvider).value ?? const {};

    return Scaffold(
      backgroundColor: Uni.bg,
      appBar: AppBar(
        title: Text('${s.t('Replace')} ${widget.out.player.name}',
            maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          TextButton(
            onPressed: _reset,
            child: Text(s.t('Reset filters')),
          ),
        ],
      ),
      body: playersAsync.when(
        loading: () => Center(
          child: CircularProgressIndicator(color: Uni.accent),
        ),
        error: (e, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(uniPlayersProvider),
            child: Text(s.t('Retry')),
          ),
        ),
        data: (players) {
          if (players.isEmpty) {
            return Center(child: Text(s.t('The market is empty.')));
          }
          final lo = players.map((p) => p.price).reduce((a, b) => a < b ? a : b);
          final hi = players.map((p) => p.price).reduce((a, b) => a > b ? a : b);
          final minPrice = (lo * 2).floorToDouble() / 2;
          final maxPrice = (hi * 2).ceilToDouble() / 2;
          _range ??= RangeValues(minPrice, maxPrice);
          final range = _range!;

          final batches = players.map((p) => p.batch).toSet().toList()
            ..sort((a, b) {
              final na = int.tryParse(a) ?? 999;
              final nb = int.tryParse(b) ?? 999;
              return na.compareTo(nb);
            });

          final query = _search.text.trim().toLowerCase();
          final list = players.where((p) {
            if (_position != 'All' && p.position != _position) return false;
            if (_batches.isNotEmpty && !_batches.contains(p.batch)) {
              return false;
            }
            if (p.price < range.start - 0.001 ||
                p.price > range.end + 0.001) {
              return false;
            }
            if (query.isNotEmpty && !p.name.toLowerCase().contains(query)) {
              return false;
            }
            return true;
          }).toList()
            ..sort((a, b) {
              final t = totals;
              switch (_sort) {
                case _Sort.price:
                  return b.price.compareTo(a.price);
                case _Sort.points:
                  return (t[b.id]?.points ?? 0).compareTo(t[a.id]?.points ?? 0);
                case _Sort.goals:
                  return (t[b.id]?.goals ?? 0).compareTo(t[a.id]?.goals ?? 0);
                case _Sort.assists:
                  return (t[b.id]?.assists ?? 0).compareTo(t[a.id]?.assists ?? 0);
                case _Sort.cleanSheets:
                  return (t[b.id]?.cleanSheets ?? 0)
                      .compareTo(t[a.id]?.cleanSheets ?? 0);
                case _Sort.form:
                  return (t[b.id]?.form ?? 0).compareTo(t[a.id]?.form ?? 0);
                case _Sort.selected:
                  return (ownership[b.id] ?? 0)
                      .compareTo(ownership[a.id] ?? 0);
              }
            });

          return Column(
            children: [
              _filters(s, batches, range, minPrice, maxPrice),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                          '${list.length} ${s.t('of')} ${players.length} ${s.t('players')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Uni.body(10, color: Uni.faint)),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                          '${s.t('Only')} ${widget.out.player.position} ${s.t('can replace him')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: Uni.body(9.5, color: Uni.faint)),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? Center(
                        child: Text(s.t('No players match the filters.'),
                            style: Uni.body(12, color: Uni.dim)),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 18),
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (context, i) =>
                            _row(s, list[i], totals[list[i].id]),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _filters(
    AppStrings s,
    List<String> batches,
    RangeValues range,
    double minPrice,
    double maxPrice,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Uni.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            style: Uni.body(12.5),
            decoration: InputDecoration(
              isDense: true,
              hintText: s.t('Search by name'),
              prefixIcon: Icon(Icons.search, size: 18, color: Uni.faint),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      icon: Icon(Icons.close, size: 16, color: Uni.faint),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final pos in ['All', 'GK', 'DEF', 'MID', 'FWD'])
                  _chip(pos == 'All' ? s.t('All') : pos, pos == _position, () {
                    setState(() => _position = pos);
                  }),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip(s.t('All batches'), _batches.isEmpty, () {
                  setState(() => _batches.clear());
                }),
                for (final b in batches)
                  _chip('${s.t('Batch')} $b', _batches.contains(b), () {
                    setState(() {
                      if (!_batches.remove(b)) _batches.add(b);
                    });
                  }),
              ],
            ),
          ),
          Row(
            children: [
              Text(s.t('Price'), style: Uni.body(10, color: Uni.dim)),
              Expanded(
                child: RangeSlider(
                  values: range,
                  min: minPrice,
                  max: maxPrice,
                  divisions:
                      ((maxPrice - minPrice) * 2).clamp(1, 40).toInt(),
                  labels: RangeLabels(
                    '£${range.start.toStringAsFixed(1)}',
                    '£${range.end.toStringAsFixed(1)}',
                  ),
                  onChanged: (v) => setState(() => _range = v),
                ),
              ),
              Text('£${range.start.toStringAsFixed(1)}–${range.end.toStringAsFixed(1)}',
                  style: Uni.num(8.5, color: Uni.dim)),
            ],
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Text(s.t('Sort'), style: Uni.body(10, color: Uni.dim)),
                for (final srt in _Sort.values)
                  _chip(s.t(srt.label), srt == _sort,
                      () => setState(() => _sort = srt)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool active, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: active ? Uni.accent.withValues(alpha: 0.14) : Uni.surface2,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: active ? Uni.accent.withValues(alpha: 0.6) : Uni.line),
          ),
          child: Text(label,
              style: Uni.body(9.5,
                  color: active ? Uni.accent : Uni.dim,
                  weight: FontWeight.w600)),
        ),
      ),
    );
  }

  Widget _row(AppStrings s, UniPlayer p, UniPlayerTotals? totals) {
    final reason = _reason(s, p);
    final enabled = reason == null;
    final t = totals ?? UniPlayerTotals.empty;
    final (body, sleeve, num) = Uni.kit(int.tryParse(p.batch) ?? -1);

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: enabled ? () => Navigator.of(context).pop(p) : null,
          child: Container(
            padding: const EdgeInsets.fromLTRB(9, 7, 10, 7),
            decoration: Uni.card(
              color: Uni.surface2,
              radius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 26,
                  height: 30,
                  child: CustomPaint(
                    painter: JerseyPainter(
                      color: body,
                      sleeveColor: sleeve,
                      number: _digits(p.club?.shortName),
                      numberColor: num,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Uni.title(11.5)),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          _tag('B${p.batch}', Uni.blue),
                          const SizedBox(width: 4),
                          _tag(p.position, Uni.green),
                          if (p.hasFlag) ...[
                            const SizedBox(width: 4),
                            _tag(uniStatusCode(p.status),
                                uniStatusColor(p.status)),
                          ],
                          if (reason != null) ...[
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(reason,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Uni.body(8.5, color: Uni.warn)),
                            ),
                          ],
                        ],
                      ),
                      if (p.hasFlag && p.availabilityReason != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          p.availabilityReason!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Uni.body(8.5, color: uniStatusColor(p.status)),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _stat('£${p.price.toStringAsFixed(1)}', Uni.accent),
                _stat('${t.points}', Uni.text),
                _stat('${t.goals}', Uni.dim),
                _stat('${t.assists}', Uni.dim),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String? _reason(AppStrings s, UniPlayer p) {
    if (widget.ownedIds.contains(p.id)) return s.t('In squad');
    if (!p.isActive) return s.t('Unavailable');
    if (p.position != widget.out.player.position) return s.t('Wrong position');
    if (p.price > widget.maxPrice + 0.001) return s.t('Over budget');
    final limit = widget.clubLimits[p.clubId] ?? 4;
    if ((widget.clubCounts[p.clubId] ?? 0) >= limit) {
      return limit >= 6 ? s.t('Max 6/batch') : s.t('Max 4/batch');
    }
    return null;
  }

  Widget _tag(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(label,
            style: Uni.num(7.5, color: color, weight: FontWeight.w700)),
      );

  Widget _stat(String value, Color color) => SizedBox(
        width: 36,
        child: Text(
          value,
          textAlign: TextAlign.right,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Uni.num(10, color: color, weight: FontWeight.w700),
        ),
      );

  void _reset() {
    setState(() {
      _search.clear();
      _position = widget.out.player.position;
      _batches.clear();
      _range = null;
      _sort = _Sort.price;
    });
  }

  static String? _digits(String? short) {
    if (short == null || short.isEmpty) return null;
    return RegExp(r'(\d+)').firstMatch(short)?.group(1);
  }
}