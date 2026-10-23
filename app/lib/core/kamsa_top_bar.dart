import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import 'theme.dart';

/// Shared top app bar used by every shell screen (home / pitch / transfers /
/// standings). Matches the design ground truth (design/05-pitch, 18-standings):
/// gradient-framed logo, "KaMSA Fantasy" + GW badge, a subtitle line, an
/// optional trailing pill supplied by the screen, and the profile avatar.
class KamsaTopBar extends StatelessWidget {
  const KamsaTopBar({
    super.key,
    this.gwNumber,
    required this.subtitle,
    this.trailing,
    this.displayName,
  });

  /// Current/selected gameweek — renders the `GWn` badge when non-null.
  final int? gwNumber;

  /// Secondary line under the brand (per-screen).
  final String subtitle;

  /// Optional right-side pill (points / budget / gameweek …).
  final Widget? trailing;

  /// Name used to derive the avatar initials.
  final String? displayName;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: const BoxDecoration(
        color: K.header,
        border: Border(bottom: BorderSide(color: K.lineDark)),
      ),
      child: Row(
        children: [
          // brand mark — gradient frame like the design
          Container(
            width: 36,
            height: 36,
            padding: const EdgeInsets.all(1.5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              gradient: const LinearGradient(
                begin: Alignment.bottomLeft,
                end: Alignment.topRight,
                colors: [K.cyan, Color(0xFF1E88E5), Color(0xFFF97316)],
              ),
            ),
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: K.canvas,
                borderRadius: BorderRadius.circular(8.5),
              ),
              child: Image.asset('assets/branding/kamsa_logo_dark.png', fit: BoxFit.contain),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text(
                      'KaMSA Fantasy',
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.2,
                      ),
                    ),
                    if (gwNumber != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: K.badgeBg,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: K.cyan.withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          'GW$gwNumber',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: K.primary,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFFCBD5E1),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ],
          const SizedBox(width: 8),
          // avatar → profile (logout lives there)
          GestureDetector(
            onTap: () => context.push('/profile'),
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: K.canvas,
                border: Border.all(color: K.cyan, width: 1.5),
              ),
              child: Text(
                initials(displayName),
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: K.primary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Circle avatar initials — kept identical to the pre-existing per-screen helper.
String initials(String? name) {
  final raw = (name ?? '').trim();
  if (raw.isEmpty) return '—';
  final words = raw
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty && w != 'د.' && w != 'د')
      .toList();
  if (words.isEmpty) return '—';
  if (words.length == 1) return String.fromCharCodes(words.first.runes.take(2));
  return '${String.fromCharCodes(words[0].runes.take(1))}.'
      '${String.fromCharCodes(words[1].runes.take(1))}';
}

/// Money formatter shared across screens: `£92.5m`, `-£1.0m`, …
String money(double v) {
  final sign = v < 0 ? '-' : '';
  return '$sign£${v.abs().toStringAsFixed(1)}m';
}

/// Money left in the bank for a 15-man squad (£100m budget).
double budgetInBank(Iterable<dynamic> squad) {
  var spent = 0.0;
  for (final p in squad) {
    spent += (p.purchasedPrice as num).toDouble();
  }
  return 100.0 - spent;
}
