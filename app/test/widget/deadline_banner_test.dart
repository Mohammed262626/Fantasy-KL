import 'package:fantasy_kl/core/models.dart';
import 'package:fantasy_kl/features/pitch/deadline_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

FGameweek gwAt(DateTime deadline) => FGameweek(
      id: 'g1',
      number: 5,
      title: 'GW5',
      deadlineAt: deadline,
      isPublished: false,
    );

Widget wrap(FGameweek gw) => MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: DeadlineBanner(gw: gw)),
      ),
    );

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('shows the GW number, date and a ticking countdown', (tester) async {
    final gw = gwAt(DateTime.now().add(const Duration(days: 2, hours: 3)));
    await tester.pumpWidget(wrap(gw));

    expect(find.text('الموعد النهائي للجولة 5'), findsOneWidget);
    expect(find.text('GW5'), findsOneWidget);
    expect(find.text('انتهت المهلة'), findsNothing);

    final countdown = find.byWidgetPredicate((w) =>
        w is Text && w.data != null && RegExp(r'^\d+ي \d{2}:\d{2}:\d{2}$').hasMatch(w.data!));
    expect(countdown, findsOneWidget);

    await tester.tap(find.byType(Text).first); // no-op, keeps the frame alive
    await tester.pump(const Duration(seconds: 1));

    // Dispose so the periodic timer is cancelled.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('shows the lock state after the deadline', (tester) async {
    final gw = gwAt(DateTime.now().subtract(const Duration(minutes: 5)));
    await tester.pumpWidget(wrap(gw));

    expect(find.text('انتهت المهلة'), findsOneWidget);
    expect(find.textContaining('الموعد النهائي'), findsOneWidget);
    expect(find.text('GW5'), findsOneWidget);
  });

  testWidgets('clock text follows the Arabic weekday/time format', (tester) async {
    final deadline = DateTime.now().add(const Duration(days: 1));
    final gw = gwAt(deadline);
    await tester.pumpWidget(wrap(gw));

    final expected = '${arWeekday(deadline)} ${arClock(deadline)} • قبل انطلاق أول مباراة';
    expect(find.text(expected), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}