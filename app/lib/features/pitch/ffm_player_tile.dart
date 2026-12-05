import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/models.dart';
import '../../core/paper_theme.dart';
import '../../core/player_avatar.dart';

/// FFM-style player tile for the squad builder.
///
/// Concept borrowed from Fantasy Football Manager Pro's "My Team" screen:
/// a big painted kit, a dark name plate, a price band and a thin status bar
/// underneath — the kit carries the identity, the plates carry the facts.
///
/// The plate colours are intentionally fixed (near-black + white) instead of
/// theme tokens: this widget only ever sits on the green pitch, and the paper
/// "ink" colour flips to cream in the night theme, which would vanish there.
class FfmPlayerTile extends StatelessWidget {
  const FfmPlayerTile({
    super.key,
    this.player,
    required this.position,
    this.isCaptain = false,
    this.isVice = false,
    this.justChanged = false,
    this.onTap,
    this.width = 68,
  });

  /// Null renders the empty "tap to pick" slot for [position].
  final FPlayer? player;

  /// GK | DEF | MID | FWD — shown on the empty slot.
  final String position;

  final bool isCaptain;
  final bool isVice;
  final bool justChanged;
  final VoidCallback? onTap;
  final double width;

  static const _plate = Color(0xE6141414);
  static const _band = Color(0xE62A2A2A);
  static const _white = Color(0xFFF6F1E7);
  static const _barIdle = Color(0x33000000);

  static const _kitPalette = [
    Color(0xFF1D4630),
    Color(0xFFBF5520),
    Color(0xFFC0973C),
    Color(0xFF6B4A2E),
    Color(0xFF3D5C55),
    Color(0xFF8E3B2C),
    Color(0xFF77733A),
  ];

  static const _positionAr = {
    'GK': 'حارس',
    'DEF': 'دفاع',
    'MID': 'وسط',
    'FWD': 'هجوم',
  };

  Color _kitColor(String short) {
    if (short.isEmpty) return const Color(0xFF3D5C55);
    final m = RegExp(r'(\d+)').firstMatch(short);
    if (m != null) {
      return _kitPalette[int.parse(m.group(1)!) % _kitPalette.length];
    }
    return batchColor(short);
  }

  static String? _kitNumber(String? teamShort) {
    if (teamShort == null || teamShort.isEmpty) return null;
    return RegExp(r'(\d+)').firstMatch(teamShort)?.group(1);
  }

  Color _statusBar(FPlayer p) => switch (p.status) {
        'available' => const Color(0xFF3FBF6A),
        'injured' => const Color(0xFFE05A47),
        'suspended' => const Color(0xFFE0B755),
        _ => const Color(0xFF8A8A8A),
      };

  @override
  Widget build(BuildContext context) {
    final p = player;
    if (p == null) {
      return SizedBox(
        width: width,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Column(
            children: [
              Container(
                width: 50,
                height: 46,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white70, width: 1.3),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.add, color: Colors.white, size: 18),
                    Text(
                      _positionAr[position] ?? position,
                      style: const TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: width - 4,
                padding: const EdgeInsets.symmetric(vertical: 2.5),
                decoration: BoxDecoration(
                  color: _plate,
                  borderRadius: BorderRadius.circular(3),
                ),
                child: const Text(
                  'اختر لاعباً',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.w700,
                    color: Colors.white70,
                  ),
                ),
              ),
              Container(
                width: width - 4,
                height: 12,
                decoration: const BoxDecoration(
                  color: _band,
                  borderRadius: BorderRadius.vertical(bottom: Radius.circular(3)),
                ),
              ),
              Container(
                width: width - 4,
                height: 3,
                decoration: const BoxDecoration(
                  color: _barIdle,
                  borderRadius: BorderRadius.vertical(bottom: Radius.circular(2)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final gk = p.isGk;
    final kit = gk ? const Color(0xFFD9A441) : _kitColor(p.teamShort);

    return SizedBox(
      width: width,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.bottomCenter,
              children: [
                SizedBox(
                  width: 54,
                  height: 44,
                  child: CustomPaint(
                    painter: JerseyPainter(
                      color: kit,
                      number: _kitNumber(p.teamShort),
                      numberColor: Colors.white,
                    ),
                  ),
                ),
                // small headshot badge, so the player is recognisable at a glance
                Positioned(
                  bottom: -3,
                  left: 4,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: _white, width: 1.2),
                    ),
                    child: PlayerAvatar(
                      name: p.name,
                      photoUrl: p.photoUrl,
                      batchShort: p.teamShort,
                      size: 19,
                    ),
                  ),
                ),
                if (!p.isAvailable)
                  Positioned(
                    top: -2,
                    left: 2,
                    child: Container(
                      width: 14,
                      height: 14,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE05A47),
                        shape: BoxShape.circle,
                        border: Border.all(color: _white, width: 1),
                      ),
                      child: const Text(
                        '!',
                        style: TextStyle(
                          fontSize: 9,
                          height: 1,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                if (isCaptain || isVice)
                  Positioned(
                    top: -3,
                    right: 2,
                    child: Container(
                      width: 17,
                      height: 17,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isCaptain ? const Color(0xFFE0B755) : _plate,
                        shape: BoxShape.circle,
                        border: Border.all(color: _white, width: 1),
                      ),
                      child: Text(
                        isCaptain ? 'C' : 'V',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          color: isCaptain ? _plate : _white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Container(
              width: width,
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2.5),
              decoration: const BoxDecoration(
                color: _plate,
                borderRadius: BorderRadius.vertical(top: Radius.circular(3)),
              ),
              child: Text(
                p.name,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 8.5,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  color: _white,
                ),
              ),
            ),
            Container(
              width: width,
              padding: const EdgeInsets.symmetric(vertical: 1.5),
              decoration: const BoxDecoration(color: _band),
              child: Text(
                p.price.toStringAsFixed(1),
                textAlign: TextAlign.center,
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 8.5,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  color: _white,
                ),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: width,
              height: 3,
              decoration: BoxDecoration(
                color: justChanged ? const Color(0xFFBF5520) : _statusBar(p),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(2)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}