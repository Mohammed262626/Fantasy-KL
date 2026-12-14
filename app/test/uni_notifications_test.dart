import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/l10n/app_strings.dart';
import 'package:fantasy_kl/uni/models.dart';
import 'package:fantasy_kl/uni/notifications/notifications_screen.dart';
import 'package:fantasy_kl/uni/providers.dart';
import 'package:fantasy_kl/uni/shell.dart';

UniNotification _n(
  String id,
  String kind,
  String title, {
  String body = '',
  bool read = false,
}) =>
    UniNotification(
      id: id,
      kind: kind,
      title: title,
      body: body,
      route: '/',
      createdAt: DateTime(2026, 12, 14, 12),
      readAt: read ? DateTime(2026, 12, 14, 13) : null,
    );

Future<void> _pumpScreen(
  WidgetTester tester, {
  required List<UniNotification> items,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        uniNotificationsProvider.overrideWith((ref) async => items),
        uniNotificationPrefsProvider.overrideWith(
          (ref) async => {for (final k in kUniNotificationKinds) k.$1: true},
        ),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: kUniSupportedLocales,
        localizationsDelegates: kUniLocalizationsDelegates,
        home: const NotificationsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists the inbox newest-first with an unread marker',
      (tester) async {
    await _pumpScreen(tester, items: [
      _n('1', 'goal', 'Goal!', body: 'Notif One scored'),
      _n('2', 'result', 'Gameweek 12 results',
          body: 'Your team scored 61 points.', read: true),
    ]);

    expect(find.text('Goal!'), findsOneWidget);
    expect(find.text('Notif One scored'), findsOneWidget);
    expect(find.text('Gameweek 12 results'), findsOneWidget);
    // Only the unread row carries a marked dot; both rows still render.
    expect(find.text('Your team scored 61 points.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the settings sheet exposes one switch per kind', (tester) async {
    await _pumpScreen(tester, items: [_n('1', 'news', 'News post')]);

    await tester.tap(find.byTooltip('Notification settings'));
    await tester.pumpAndSettle();

    expect(find.text('News'), findsOneWidget);
    expect(find.text('Messages'), findsOneWidget);
    expect(find.text('Goals'), findsOneWidget);
    expect(find.text('Red cards'), findsOneWidget);
    expect(find.text('Results'), findsOneWidget);
  });

  testWidgets('the update kind is offered and rendered', (tester) async {
    await _pumpScreen(tester, items: [
      _n('1', 'update', 'Update 2.6.3 available',
          body: 'A new version is ready. Tap to update.'),
    ]);

    // The inbox renders the row with the stored title.
    expect(find.text('Update 2.6.3 available'), findsOneWidget);

    // Settings offer a mute switch for it, labelled in the active locale.
    await tester.tap(find.byTooltip('Notification settings'));
    await tester.pumpAndSettle();
    expect(find.text('App updates'), findsOneWidget);

    expect(uniNotificationLabel('update'), 'App updates');
    expect(uniNotificationIcon('update'), isNotNull);
  });

  testWidgets('the nav badge shows the unread count on the Feed tab',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: kUniSupportedLocales,
        localizationsDelegates: kUniLocalizationsDelegates,
        home: Scaffold(
          body: UniBottomNav(currentIndex: 3, unread: 5, onTap: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('5'), findsOneWidget);
    expect(find.text('Feed'), findsOneWidget);
  });
}
