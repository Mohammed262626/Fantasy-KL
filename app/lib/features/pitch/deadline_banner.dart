import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/models.dart';
import '../../core/theme.dart';

const _arWeekdays = [
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];

/// Arabic weekday for [d] (DateTime.weekday: 1 = Monday … 7 = Sunday).
String arWeekday(DateTime d) => _arWeekdays[d.weekday - 1];

/// 12-hour Arabic time, e.g. `4:00 م`.
String arClock(DateTime d) {
  final h24 = d.hour;
  final h = h24 % 12 == 0 ? 12 : h24 % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${h24 < 12 ? 'ص' : 'م'}';
}

/// الموعد النهائي للجولة {n} — deadline banner for the open transfer window
/// (design/05-pitch element #2).
///
/// The ticking clock lives in its own [ValueListenableBuilder] so a second
/// passing never rebuilds the pitch screen (review amendment A2).
class DeadlineBanner extends StatelessWidget {
  const DeadlineBanner({super.key, required this.gw});

  final FGameweek gw;

  @override
  Widget build(BuildContext context) {
    final deadline = gw.deadlineAt.toLocal();
    final passed = !DateTime.now().isBefore(deadline);

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      decoration: BoxDecoration(
        color: K.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: K.lineDark),
      ),
      child: Row(
        children: [
          const Icon(Icons.schedule, size: 18, color: K.cyan),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        'الموعد النهائي للجولة ${gw.number}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: K.badgeBg,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: K.cyan.withValues(alpha: 0.3)),
                      ),
                      child: Text(
                        'GW${gw.number}',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: K.primary,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${arWeekday(deadline)} ${arClock(deadline)} • قبل انطلاق أول مباراة',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, color: K.textDim, height: 1.3),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (passed)
            const Text(
              'انتهت المهلة',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: K.amber),
            )
          else
            _Countdown(deadline: deadline),
        ],
      ),
    );
  }
}

/// `HH:MM:SS` ticker — rebuilds only itself, once per second.
class _Countdown extends StatefulWidget {
  const _Countdown({required this.deadline});

  final DateTime deadline;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  late final ValueNotifier<Duration> _left = ValueNotifier(_remaining());
  Timer? _timer;

  Duration _remaining() {
    final d = widget.deadline.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final next = _remaining();
      if (next != _left.value) _left.value = next;
      if (next == Duration.zero) _timer?.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _left.dispose();
    super.dispose();
  }

  static String _fmt(Duration d) {
    String two(int v) => v.toString().padLeft(2, '0');
    final hhmmss = '${two(d.inHours % 24)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
    return d.inDays > 0 ? '${d.inDays}ي $hhmmss' : hhmmss;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: _left,
      builder: (_, left, __) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: K.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: K.outline),
        ),
        child: Text(
          _fmt(left),
          style: GoogleFonts.jetBrainsMono(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: K.primary,
          ),
        ),
      ),
    );
  }
}
