import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'paper_theme.dart';

/// Shared top app bar used by every shell screen (pitch / transfers /
/// standings / profile). «ورق كسلا»: a cream strip with a 2px ink rule, a
/// stamped brand mark, an optional trailing pill and the profile initials.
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
      decoration: BoxDecoration(
        color: P.paper,
        border: Border(bottom: BorderSide(color: P.ink, width: 2)),
      ),
      child: Row(
        children: [
          // brand mark — stamped square, no gradient
          Container(
            width: 36,
            height: 36,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: P.green,
              border: Border.all(color: P.ink, width: 1.8),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Image.asset('assets/branding/kamsa_logo_dark.png', fit: BoxFit.contain),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    // the badge can be wide in Arabic — let the brand shrink
                    Flexible(
                      child: Text(
                        'KaMSA Fantasy',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: pTitle(15, color: P.ink),
                      ),
                    ),
                    if (gwNumber != null) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: P.paperShade,
                            borderRadius: BorderRadius.circular(2),
                            border: Border.all(color: P.ink, width: 1.4),
                          ),
                          child: Text(
                            'الجولة $gwNumber',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: pLabel(9.5, color: P.inkSoft),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: pLabel(10.5, color: P.muted),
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
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: P.paperShade,
                borderRadius: BorderRadius.circular(3),
                border: Border.all(color: P.ink, width: 1.8),
              ),
              child: Text(
                initials(displayName),
                style: pTitle(11, color: P.green),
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
