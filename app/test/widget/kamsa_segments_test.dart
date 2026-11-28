import 'package:fantasy_kl/core/kamsa_segments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget wrap(Widget child, {TextDirection dir = TextDirection.rtl}) =>
    Directionality(
      textDirection: dir,
      child: MaterialApp(
        home: Scaffold(body: Center(child: SizedBox(width: 320, child: child))),
      ),
    );

void main() {
  testWidgets('renders every label and reports taps', (tester) async {
    var selected = 0;
    await tester.pumpWidget(wrap(KamsaSegments(
      labels: const ['تشكيلتي', 'النقاط', 'الانتقالات'],
      index: selected,
      onChanged: (i) => selected = i,
    )));

    for (final label in ['تشكيلتي', 'النقاط', 'الانتقالات']) {
      expect(find.text(label), findsOneWidget);
    }

    await tester.tap(find.text('النقاط'));
    await tester.pump();
    expect(selected, 1);
  });

  testWidgets('filled style renders and taps', (tester) async {
    var selected = 0;
    await tester.pumpWidget(wrap(KamsaSegments(
      labels: const ['الكل', '29', '30'],
      index: selected,
      onChanged: (i) => selected = i,
      style: KamsaSegmentStyle.filled,
    )));

    await tester.tap(find.text('30'));
    await tester.pump();
    expect(selected, 2);
  });

  testWidgets('long labels do not overflow', (tester) async {
    await tester.pumpWidget(wrap(KamsaSegments(
      labels: const ['اسم طويل جداً للقسم', 'قصير'],
      index: 0,
      onChanged: (_) {},
    )));
    expect(tester.takeException(), isNull);
  });
}