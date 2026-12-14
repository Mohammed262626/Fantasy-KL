import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import 'theme.dart';

/// Shows [message] as a floating toast in the bottom corner: an icon, the
/// message and a dismiss button. Errors use the warn colour and are surfaced
/// here rather than inline. Auto-dismisses after 4 seconds.
///
/// When [onTap] is given the whole toast becomes tappable (used by foreground
/// push messages to open the screen they refer to).
void showUniToast(
  BuildContext context,
  String message, {
  bool error = false,
  VoidCallback? onTap,
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      width: 256,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 4),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      content: GestureDetector(
        onTap: onTap == null
            ? null
            : () {
                messenger.hideCurrentSnackBar();
                onTap();
              },
        child: Row(
          children: [
            Icon(
              error
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_outline_rounded,
              size: 17,
              color: error ? Uni.warn : Uni.accent,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(message, style: Uni.body(12.5))),
            InkWell(
              onTap: messenger.hideCurrentSnackBar,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.close_rounded, size: 15, color: Uni.faint),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The availability vocabulary, shared by the app and the database.
///
/// Mirrors `public.uni_player_status_code` / `uni_player_status_rank`:
/// `available` → `doubtful` → `injured` → `suspended` → `unavailable`.
const uniAvailabilityStatuses = <String>[
  'available',
  'doubtful',
  'injured',
  'suspended',
  'unavailable',
];

/// Short code shown on a shirt badge: S / I / D / OUT (OK when available).
String uniStatusCode(String status) => switch (status) {
  'suspended' => 'S',
  'injured' => 'I',
  'doubtful' => 'D',
  'unavailable' => 'OUT',
  _ => 'OK',
};

/// The colour an availability state renders in, wherever it appears.
Color uniStatusColor(String status) => switch (status) {
  'suspended' => Uni.warnDot,
  'injured' => Uni.warn,
  'unavailable' => Uni.warnDot,
  'doubtful' => Uni.amber,
  _ => Uni.green,
};

/// The icon an availability state renders with (icon + reason everywhere).
IconData uniStatusIcon(String status) => switch (status) {
  'suspended' => Icons.gavel_rounded,
  'injured' => Icons.medical_services_rounded,
  'unavailable' => Icons.cancel_rounded,
  'doubtful' => Icons.warning_amber_rounded,
  _ => Icons.check_circle_rounded,
};

/// Localised label for an availability state.
String uniStatusLabel(AppStrings s, String status) => switch (status) {
  'suspended' => s.t('Suspended'),
  'injured' => s.t('Injured'),
  'unavailable' => s.t('Unavailable'),
  'doubtful' => s.t('Doubtful'),
  _ => s.t('Available'),
};

/// Small pill showing a player's availability code in its state colour.
///
/// Used on shirt overlays and compact rows. Nothing is drawn for fully
/// available players, so callers can drop it in unconditionally.
class UniStatusBadge extends StatelessWidget {
  const UniStatusBadge({
    super.key,
    required this.status,
    this.width = 18,
    this.height = 18,
    this.fontSize,
  });

  final String status;
  final double width;
  final double height;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    if (status == 'available') return const SizedBox.shrink();
    final color = uniStatusColor(status);
    final code = uniStatusCode(status);
    return Container(
      width: code.length > 1 ? null : width,
      height: height,
      padding: code.length > 1
          ? const EdgeInsets.symmetric(horizontal: 4)
          : null,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(height / 2),
        border: Border.all(color: Uni.bg, width: 1.2),
      ),
      child: Text(
        code,
        style: Uni.num(
          fontSize ?? (height * 0.5).clamp(6.5, 11).toDouble(),
          color: Colors.white,
          weight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// One-line availability readout: icon + label + reason (+ return gameweek).
///
/// The brief asks for "icon + reason everywhere" and for the app to warn
/// rather than block, so this is purely informational.
class UniAvailabilityLine extends StatelessWidget {
  const UniAvailabilityLine({
    super.key,
    required this.status,
    this.reason,
    this.returnGameweek,
    this.textSize = 10,
    this.alignEnd = false,
  });

  final String status;
  final String? reason;
  final int? returnGameweek;
  final double textSize;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    if (status == 'available' &&
        (reason == null || reason!.trim().isEmpty) &&
        returnGameweek == null) {
      return const SizedBox.shrink();
    }
    final s = AppStrings.of(context);
    final color = uniStatusColor(status);
    final detail = <String>[
      if (reason != null && reason!.trim().isNotEmpty) reason!.trim(),
      if (returnGameweek != null) '${s.t('Back for GW')} $returnGameweek',
    ].join(' · ');
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment:
          alignEnd ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        Icon(uniStatusIcon(status), size: textSize + 2, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            detail.isEmpty
                ? uniStatusLabel(s, status)
                : '${uniStatusLabel(s, status)} · $detail',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: alignEnd ? TextAlign.end : TextAlign.start,
            style: Uni.body(textSize, color: color, weight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// A modal sheet that becomes a centred card on wide screens (≥700px).
///
/// Below 700px it is a normal bottom sheet; at or above it renders a floating
/// card capped at 560px so the same content reads well on tablets. The route
/// is modal, so focus is trapped and Esc/backdrop dismissal still works.
/// A "load more" footer for a paged list. Renders only when the current window
/// is full (so there may be more rows), and disables itself while loading.
class UniLoadMore extends StatelessWidget {
  const UniLoadMore({
    super.key,
    required this.visible,
    required this.onTap,
    this.loading = false,
  });

  final bool visible;
  final VoidCallback onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final s = AppStrings.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 14),
      child: Center(
        child: loading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : TextButton.icon(
                onPressed: onTap,
                icon: const Icon(Icons.expand_more_rounded, size: 18),
                label: Text(s.t('Load more')),
              ),
      ),
    );
  }
}

Future<T?> showUniSheet<T>({
  required BuildContext context,
  required Widget Function(BuildContext context) builder,
}) {
  final wide = MediaQuery.sizeOf(context).width >= 700;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: wide ? Colors.transparent : Uni.surface,
    barrierColor: Colors.black.withValues(alpha: 0.5),
    constraints: wide ? const BoxConstraints(maxWidth: 560) : null,
    shape: wide
        ? null
        : const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(Uni.rSheet)),
          ),
    builder: (ctx) {
      if (!wide) return builder(ctx);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Material(
            color: Uni.surface,
            borderRadius: BorderRadius.circular(Uni.rSheet),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(child: builder(ctx)),
          ),
        ),
      );
    },
  );
}

/// Standard body for a [showUniSheet]: a grab handle on phones, a title with an
/// optional subtitle, the content and a right-aligned row of actions. On wide
/// screens the sheet is already a centred card, so the handle is dropped.
class UniSheetFrame extends StatelessWidget {
  const UniSheetFrame({
    super.key,
    required this.title,
    this.subtitle,
    required this.content,
    this.actions = const [],
  });

  final String title;
  final String? subtitle;
  final Widget content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, wide ? 20 : 10, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!wide) ...[
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Uni.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          Text(title, style: Uni.title(17)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: Uni.body(11.5, color: Uni.dim)),
          ],
          const SizedBox(height: 16),
          // On phones the content scrolls inside the sheet; on wide screens
          // [showUniSheet] already wraps the whole card in a scroll view, so an
          // inner one would fight for height.
          if (wide)
            content
          else
            Flexible(child: SingleChildScrollView(child: content)),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 20),
            // Wrap, not Row: a long action label (e.g. a WhatsApp fallback)
            // must flow onto a second line instead of overflowing the sheet.
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }
}

/// A destructive/confirm button that reads on both palettes.
ButtonStyle uniDangerButtonStyle() => FilledButton.styleFrom(
      backgroundColor: Uni.warn,
      foregroundColor: Uni.isDark ? const Color(0xFF2B0A08) : Colors.white,
    );

/// Confirmation rendered as a centred [showUniSheet]. Returns true only when
/// the user confirms.
Future<bool> showUniConfirm(
  BuildContext context, {
  required String title,
  String? message,
  String? confirmLabel,
  bool danger = false,
}) async {
  final s = AppStrings.of(context);
  final ok = await showUniSheet<bool>(
    context: context,
    builder: (ctx) => UniSheetFrame(
      title: title,
      content: message == null
          ? const SizedBox.shrink()
          : Text(message, style: Uni.body(12, color: Uni.dim)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(s.t('Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: danger ? uniDangerButtonStyle() : null,
          child: Text(confirmLabel ?? s.t('Confirm')),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Brand mark: a lime ring with a pitch inside.
class UniLogo extends StatelessWidget {
  const UniLogo({super.key, this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Uni.surface2,
        border: Border.all(color: Uni.accent, width: 2),
        boxShadow: [
          BoxShadow(
            color: Uni.accent.withValues(alpha: 0.18),
            blurRadius: size * 0.45,
            spreadRadius: 2,
          ),
        ],
      ),
      child: ClipOval(
        child: CustomPaint(
          painter: _MiniPitchPainter(),
          child: Center(
            child: Icon(Icons.sports_soccer,
                size: size * 0.46, color: Uni.text),
          ),
        ),
      ),
    );
  }
}

/// Official KaMSA Kassala brand mark — the same artwork as the app icon and
/// the native launch screen. Placed on a dark navy tile so the white wordmark
/// stays legible in both light and dark themes.
class KamsaLogo extends StatelessWidget {
  const KamsaLogo({super.key, this.width = 240});

  final double width;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(width * 0.07),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1830),
        borderRadius: BorderRadius.circular(Uni.rCard),
        border: Border.all(color: Uni.accent.withValues(alpha: 0.25)),
      ),
      child: Image.asset(
        'assets/branding/kamsa_logo_dark.png',
        width: width,
        fit: BoxFit.contain,
      ),
    );
  }
}

/// Faint pitch stripes used behind splash / auth.
class PitchBackdrop extends StatelessWidget {
  const PitchBackdrop({super.key, required this.child, this.opacity = 1});

  final Widget child;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: Uni.bg),
        Opacity(opacity: opacity, child: CustomPaint(painter: _StripePainter())),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Uni.bg.withValues(alpha: 0.15),
                  Uni.bg.withValues(alpha: 0.75),
                  Uni.bg,
                ],
                stops: const [0, 0.55, 1],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Standard page frame inside the bottom-nav shell.
class UniPage extends StatelessWidget {
  const UniPage({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    required this.child,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: Uni.title(21)),
                      if (subtitle != null) ...[
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              margin: const EdgeInsetsDirectional.only(end: 6),
                              decoration: BoxDecoration(
                                color: Uni.accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                            Flexible(
                              child: Text(
                                subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Uni.body(11.5,
                                    color: Uni.dim, weight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                ...actions,
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Placeholder for a screen whose build step has not landed yet.
class UniStub extends StatelessWidget {
  const UniStub({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.step,
  });

  final IconData icon;
  final String title;
  final String message;
  final int? step;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          decoration: Uni.card(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Uni.surface2,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Uni.line),
                ),
                child: Icon(icon, color: Uni.accent, size: 26),
              ),
              const SizedBox(height: 14),
              Text(title, textAlign: TextAlign.center, style: Uni.title(17)),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Uni.body(12.5, color: Uni.dim),
              ),
              if (step != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: Uni.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Uni.accent.withValues(alpha: 0.35)),
                  ),
                  child: Text('${AppStrings.of(context).t('Build step')} $step',
                      style: Uni.num(10, color: Uni.accent)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StripePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Uni.pitch1.withValues(alpha: 0.55);
    const band = 42.0;
    var y = 0.0;
    var light = true;
    while (y < size.height) {
      final h = math.min(band, size.height - y);
      canvas.drawRect(Offset(0, y) & Size(size.width, h),
          light ? paint : (Paint()..color = Uni.pitch2.withValues(alpha: 0.45)));
      y += band;
      light = !light;
    }

    final line = Paint()
      ..color = Uni.text.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final s = size.width / 360.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(12 * s, 12 * s, 336 * s, size.height - 24 * s),
        Radius.circular(10 * s),
      ),
      line,
    );
    canvas.drawLine(
        Offset(12 * s, size.height / 2), Offset(348 * s, size.height / 2), line);
    canvas.drawCircle(Offset(size.width / 2, size.height / 2), 46 * s, line);
    canvas.drawRect(
      Rect.fromLTWH(size.width / 2 - 58 * s, 12 * s, 116 * s, 44 * s), line);
    canvas.drawRect(
      Rect.fromLTWH(size.width / 2 - 58 * s, size.height - 56 * s, 116 * s, 44 * s),
      line,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MiniPitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final g = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Uni.pitch1, Uni.pitch2],
      ).createShader(rect);
    canvas.drawRect(rect, g);
    final line = Paint()
      ..color = Uni.text.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawLine(
        Offset(0, size.height / 2), Offset(size.width, size.height / 2), line);
    canvas.drawCircle(Offset(size.width / 2, size.height / 2), size.width * 0.17, line);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}