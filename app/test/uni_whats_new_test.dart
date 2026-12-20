import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/uni/theme.dart';
import 'package:fantasy_kl/uni/update/whats_new.dart';

const notes = UniReleaseNotes(
  version: '2.7.0',
  title: 'ما الجديد في هذا التحديث',
  items: [
    'مباريات نصف النهائي: 33 ضد 31، و30 ضد 34',
    'في الدور النهائي يمكنك اختيار حتى 6 لاعبين من كل نادٍ من الفريقين المتأهلين',
  ],
);

void main() {
  test('parses the server payload and drops blank items', () {
    final parsed = UniReleaseNotes.fromJson({
      'version': '2.7.0',
      'title': 'What is new',
      'items': ['Semi-finals', '  ', 'Up to 6 players from a finalist club'],
    });
    expect(parsed.version, '2.7.0');
    expect(parsed.title, 'What is new');
    expect(parsed.items, [
      'Semi-finals',
      'Up to 6 players from a finalist club',
    ]);
  });

  testWidgets('renders every note item and closes on Got it', (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildUniTheme(),
        darkTheme: buildUniTheme(),
        themeMode: ThemeMode.dark,
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showUniWhatsNewSheet(ctx, notes),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text(notes.title), findsOneWidget);
    expect(find.text('v2.7.0'), findsOneWidget);
    for (final item in notes.items) {
      expect(find.text(item), findsOneWidget);
    }
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(find.text(notes.title), findsNothing);
  });
}
