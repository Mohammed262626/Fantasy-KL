import 'package:flutter/material.dart';

import 'theme.dart';

/// Visual variant of [KamsaSegments].
enum KamsaSegmentStyle {
  /// Dimmed label; the active label turns cyan with a 2px underline
  /// (FPL-style tabs, used by the pitch screen).
  underline,

  /// The active segment is filled with cyan and its text turns canvas-dark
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

  static const _track = Color(0xFF081730);
  static const _trackBorder = Color(0xFF1A2C4E);
  static const _muted = Color(0xFF8DA2C0);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _track,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _trackBorder),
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
        fontSize: 12,
        fontWeight: active ? FontWeight.w700 : FontWeight.w600,
        color: active
            ? (filled ? K.canvas : K.primary)
            : _muted.withValues(alpha: 0.8),
      ),
    );

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: filled
          ? Container(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
              decoration: BoxDecoration(
                color: active ? K.cyan : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                boxShadow: active
                    ? [BoxShadow(color: K.cyan.withValues(alpha: 0.35), blurRadius: 12)]
                    : null,
              ),
              alignment: Alignment.center,
              child: text,
            )
          : Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  text,
                  const SizedBox(height: 5),
                  Container(
                    height: 2,
                    width: 26,
                    decoration: BoxDecoration(
                      color: active ? K.primary : Colors.transparent,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
