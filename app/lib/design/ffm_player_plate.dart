// FFM-style player plate: a dark horizontal card with a painted kit, a name
// plate, position / team chips and a thin status bar at the very bottom.
//
// Used by the transfer market and any list that shows one player per row, so
// every screen speaks the same visual language as the squad builder tiles.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/models.dart';
import '../core/paper_theme.dart';
import '../core/player_avatar.dart';
import 'ffm_theme.dart';

class FfmPlayerPlate extends StatelessWidget {
  const FfmPlayerPlate({
    super.key,
    required this.player,
    this.accent = Ffm.green,
    this.leading,
    this.trailing,
    this.subtitle,
    this.captain = false,
    this.vice = false,
    this.justChanged = false,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
  });

  final FPlayer player;
  final Color accent;
  final Widget? leading;
  final Widget? trailing;
  final String? subtitle;
  final bool captain;
  final bool vice;
  final bool justChanged;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  String? _kitNumber(String? teamShort) {
    if (teamShort == null || teamShort.isEmpty) return null;
    return RegExp(r'(\d+)').firstMatch(teamShort)?.group(1);
  }

  @override
  Widget build(BuildContext context) {
    final p = player;
    final kit = p.isGk ? const Color(0xFFD9A441) : Ffm.kit(p.teamShort);
    final bar = justChanged ? Ffm.rust : Ffm.statusColor(p.status);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: Ffm.plateCard(
          color: Ffm.plate,
          radius: BorderRadius.circular(8),
          border: accent.withValues(alpha: 0.42),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: padding,
              child: Row(
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 7)],
                  _kitTile(kit),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                p.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Ffm.title(12, height: 1.1),
                              ),
                            ),
                            const SizedBox(width: 4),
                            _posChip(p),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: batchColor(p.teamShort),
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: Text(
                                p.teamShort.isEmpty ? '—' : p.teamShort,
                                style: const TextStyle(
                                  fontSize: 8,
                                  height: 1.1,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                subtitle ?? p.teamName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Ffm.label(9.5, color: Ffm.dim),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (trailing != null) ...[const SizedBox(width: 6), trailing!],
                ],
              ),
            ),
            // thin status bar: the very bottom edge carries the player state
            SizedBox(
              height: kFfmBarHeight,
              child: Row(
                children: [
                  Expanded(
                    child: Container(color: bar),
                  ),
                  if (!p.isAvailable)
                    Container(width: 14, color: Ffm.injured),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kitTile(Color kit) {
    return SizedBox(
      width: 38,
      height: 42,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          SizedBox(
            width: 34,
            height: 36,
            child: CustomPaint(
              painter: JerseyPainter(
                color: kit,
                number: _kitNumber(player.teamShort),
                numberColor: Colors.white,
              ),
            ),
          ),
          Positioned(
            bottom: -2,
            left: 0,
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Ffm.white, width: 1),
              ),
              child: PlayerAvatar(
                name: player.name,
                photoUrl: player.photoUrl,
                batchShort: player.teamShort,
                size: 16,
              ),
            ),
          ),
          if (captain || vice)
            Positioned(
              top: -2,
              right: 0,
              child: Container(
                width: 15,
                height: 15,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: captain ? Ffm.gold : Ffm.plate,
                  shape: BoxShape.circle,
                  border: Border.all(color: Ffm.white, width: 1),
                ),
                child: Text(
                  captain ? 'C' : 'V',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 8,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    color: captain ? Ffm.plate : Ffm.white,
                  ),
                ),
              ),
            ),
          if (!player.isAvailable)
            Positioned(
              top: -2,
              left: 0,
              child: Container(
                width: 13,
                height: 13,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Ffm.injured,
                  shape: BoxShape.circle,
                  border: Border.all(color: Ffm.white, width: 1),
                ),
                child: const Text(
                  '!',
                  style: TextStyle(
                    fontSize: 8,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _posChip(FPlayer p) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: Ffm.panelSoft,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: const Color(0x33F6F1E7), width: 0.8),
      ),
      child: Text(
        p.positionAr,
        style: Ffm.label(8, color: Ffm.dim, spacing: 0),
      ),
    );
  }
}