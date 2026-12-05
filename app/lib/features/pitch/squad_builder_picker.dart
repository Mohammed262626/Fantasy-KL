import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/kamsa_top_bar.dart' show money;
import '../../core/models.dart';
import '../../core/paper_theme.dart';
import '../../core/player_avatar.dart';
import '../../core/selection_rules.dart';

/// Market sheet used by the first-time squad builder.
///
/// It is position-locked: the caller opened it from a fixed slot (GK/DEF/MID/
/// FWD), so the list only offers that position. A player is disabled when he
/// is unavailable, already picked, the batch already has 4, or the remaining
/// budget cannot cover him — the same rules the server enforces, shown before
/// the tap instead of after it.
class SquadBuilderPicker extends StatefulWidget {
  const SquadBuilderPicker({
    super.key,
    required this.players,
    required this.position,
    required this.picked,
    required this.bank,
  });

  /// Every available player in the league.
  final List<FPlayer> players;

  /// GK | DEF | MID | FWD — the slot the user tapped.
  final String position;

  /// Players already staged in the builder.
  final List<FPlayer> picked;

  /// Money left in the bank.
  final double bank;

  @override
  State<SquadBuilderPicker> createState() => _SquadBuilderPickerState();
}

class _SquadBuilderPickerState extends State<SquadBuilderPicker> {
  String _search = '';

  static const _positionAr = {
    'GK': 'حراس المرمى',
    'DEF': 'خط الدفاع',
    'MID': 'خط الوسط',
    'FWD': 'خط الهجوم',
  };

  /// Staged picks as a squad list so the shared rules can be reused verbatim.
  List<FSquadPlayer> get _squad => [
        for (final p in widget.picked)
          FSquadPlayer(playerId: p.id, purchasedPrice: p.price, player: p),
      ];

  bool _matches(FPlayer p) {
    if (p.position != widget.position) return false;
    if (_search.isEmpty) return true;
    return p.name.contains(_search) ||
        p.teamName.contains(_search) ||
        p.teamShort.contains(_search);
  }

  @override
  Widget build(BuildContext context) {
    final samePos = widget.picked.where((p) => p.position == widget.position).length;
    final cap = positionCap(widget.position);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.9,
      builder: (context, scrollCtrl) => Container(
        color: P.paper,
        child: Column(
          children: [
            Container(
              width: 46,
              height: 4,
              margin: const EdgeInsets.only(top: 8, bottom: 4),
              decoration: BoxDecoration(
                color: P.hair,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: P.green,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          widget.position,
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: P.paper,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _positionAr[widget.position] ?? widget.position,
                          style: GoogleFonts.tajawal(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: P.ink,
                          ),
                        ),
                      ),
                      Text(
                        '$samePos/$cap',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: samePos >= cap ? P.rust : P.greenInk,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text('المتبقي في البنك',
                          style: TextStyle(fontSize: 11.5, color: P.muted)),
                      const SizedBox(width: 6),
                      Text(
                        money(widget.bank),
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: P.greenInk,
                        ),
                      ),
                      const Spacer(),
                      Text('${widget.picked.length}/15 لاعباً',
                          style: TextStyle(fontSize: 11.5, color: P.muted)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'بحث بالاسم أو الدفعة',
                      isDense: true,
                      prefixIcon: Icon(Icons.search, size: 19),
                    ),
                    onChanged: (v) => setState(() => _search = v.trim()),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, thickness: 1.4),
            Expanded(child: _list(scrollCtrl)),
          ],
        ),
      ),
    );
  }

  Widget _list(ScrollController scrollCtrl) {
    final squad = _squad;
    final pickedIds = widget.picked.map((p) => p.id).toSet();
    final rows = widget.players.where(_matches).toList()
      ..sort((a, b) {
        final p = b.price.compareTo(a.price);
        return p != 0 ? p : a.name.compareTo(b.name);
      });

    if (rows.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.person_search, size: 42, color: P.muted),
            const SizedBox(height: 8),
            Text('لا يوجد لاعبون متاحون لهذا المركز',
                style: TextStyle(fontSize: 12.5, color: P.muted)),
          ],
        ),
      );
    }

    return ListView.separated(
      controller: scrollCtrl,
      itemCount: rows.length,
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 14, endIndent: 14),
      itemBuilder: (context, i) {
        final p = rows[i];
        final owned = pickedIds.contains(p.id);
        final allowed = !owned && canBuyPlayer(player: p, squad: squad);
        final clubFull = !owned &&
            squad.where((s) => s.player.teamName == p.teamName).length >= kClubLimit;
        final tooPricey = !owned && !clubFull && p.price > widget.bank + 0.001;

        String? reason;
        if (owned) {
          reason = 'مختار';
        } else if (!p.isAvailable) {
          reason = 'غير متاح';
        } else if (clubFull) {
          reason = 'الدفعة مكتملة';
        } else if (tooPricey) {
          reason = 'الميزانية';
        }

        final kit = batchColor(p.teamShort);
        return Material(
          color: i.isEven ? P.paper : P.paperShade,
          child: InkWell(
            onTap: !allowed ? null : () => Navigator.of(context).pop(p),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
              child: Row(
                children: [
                  PlayerAvatar(
                    name: p.name,
                    photoUrl: p.photoUrl,
                    batchShort: p.teamShort,
                    size: 34,
                    showJersey: true,
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 3,
                    height: 26,
                    decoration: BoxDecoration(
                      color: kit,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: allowed || owned ? P.ink : P.muted,
                          ),
                        ),
                        Text(
                          '${p.teamShort} · ${p.positionAr}',
                          style: TextStyle(fontSize: 10.5, color: P.muted),
                        ),
                      ],
                    ),
                  ),
                  if (reason != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: Text(
                        reason,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: reason == 'مختار' ? P.greenInk : P.rust,
                        ),
                      ),
                    ),
                  Text(
                    money(p.price),
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: allowed || owned ? P.ink : P.muted,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    owned
                        ? Icons.check_circle
                        : !allowed
                            ? Icons.block
                            : Icons.add_circle_outline,
                    size: 19,
                    color: owned ? P.greenInk : (!allowed ? P.rust : P.muted),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}