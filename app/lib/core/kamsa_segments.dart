import 'package:flutter/material.dart';

import 'paper_theme.dart';

/// Visual variant of [KamsaSegments].
enum KamsaSegmentStyle {
  /// Dimmed label; the active label turns green with a 2px ink underline
  /// (FPL-style tabs, used by the pitch screen).
  underline,

  /// The active segment is filled with green and its text turns cream
  /// (used by standings).
  filled,
}

/// Small segmented control shared by the shell screens.
///
/// Lays the segments out with the ambient [Directionality], so in RTL
/// `index == 0` is the right-most segment — the first label in reading order.
class KamsaSegments extends StatelessWidget {
  const KamsaSegments({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.style = KamsaSegmentStyle.underline,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final KamsaSegmentStyle style;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: P.paperShade,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: P.ink, width: 1.6),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(child: _segment(labels[i], i == index, () => onChanged(i))),
          ],
        ],
      ),
    );
  }

  Widget _segment(String label, bool active, VoidCallback onTap) {
    final filled = style == KamsaSegmentStyle.filled;
    final text = Text(
      label,
      textAlign: TextAlign.center,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: PFont.display,
        fontSize: 12,
        fontWeight: active ? FontWeight.w900 : FontWeight.w600,
        color: active ? (filled ? P.paper : P.green) : P.muted,
      ),
    );

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: filled
          ? Container(
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
              decoration: BoxDecoration(
                color: active ? P.green : Colors.transparent,
                borderRadius: BorderRadius.circular(3),
                border: active ? Border.all(color: P.ink, width: 1.4) : null,
              ),
              alignment: Alignment.center,
              child: text,
            )
          : Container(
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  text,
                  const SizedBox(height: 4),
                  Container(
                    height: 2,
                    width: 26,
                    decoration: BoxDecoration(
                      color: active ? P.rust : Colors.transparent,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
