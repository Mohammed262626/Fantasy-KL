import 'package:fantasy_kl/core/app_update.dart';
import 'package:fantasy_kl/core/update_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const release = AppRelease(
  version: '1.0.1',
  tag: 'v1.0.1',
  url: 'https://github.com/o/r/releases/tag/v1.0.1',
  notes: 'notes',
);

Widget wrap(Widget child) => MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: child),
      ),
    );

void main() {
  testWidgets('shows the version and the download action', (tester) async {
    var opened = 0;
    var dismissed = 0;

    await tester.pumpWidget(wrap(UpdateBannerView(
      release: release,
      onOpen: () => opened++,
      onDismiss: () => dismissed++,
    )));

    expect(find.text('إصدار جديد v1.0.1 متاح'), findsOneWidget);
    expect(find.text('تحميل'), findsOneWidget);

    await tester.tap(find.text('تحميل'));
    await tester.pump();
    expect(opened, 1);
    expect(dismissed, 0);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    expect(dismissed, 1);
  });

  testWidgets('long tags do not overflow', (tester) async {
    await tester.pumpWidget(wrap(UpdateBannerView(
      release: const AppRelease(
        version: '10.11.12',
        tag: 'v10.11.12-experimental-build',
        url: '',
        notes: '',
      ),
      onOpen: () {},
      onDismiss: () {},
    )));

    expect(tester.takeException(), isNull);
    expect(find.textContaining('إصدار جديد'), findsOneWidget);
  });
}