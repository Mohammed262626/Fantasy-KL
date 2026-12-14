import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/l10n/app_strings.dart';
import 'package:fantasy_kl/uni/admin/admin_reports_tab.dart';
import 'package:fantasy_kl/uni/models.dart';
import 'package:fantasy_kl/uni/notifications/notifications_screen.dart';
import 'package:fantasy_kl/uni/providers.dart';
import 'package:fantasy_kl/uni/theme.dart';

UniNotification _n(int i) => UniNotification(
      id: '$i',
      kind: 'news',
      title: 'Item $i',
      createdAt: DateTime(2026, 12, 14, 12),
    );

Map<String, dynamic> _report(int i) => {
      'id': '$i',
      'status': 'open',
      'subject': 'Subject $i',
      'message': 'Message $i',
      'created_at': '2026-12-14T12:00:00Z',
    };

/// A tall surface so a whole page of rows and the footer stay laid out.
void _tallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1000, 6000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('the inbox loads a page and grows the window on Load more',
      (tester) async {
    _tallView(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          uniNotificationsProvider.overrideWith(
              (ref) async => [for (var i = 0; i < uniListPageSize; i++) _n(i)]),
          uniUnreadCountProvider.overrideWith((ref) async => 0),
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

    final container = ProviderScope.containerOf(
        tester.element(find.byType(NotificationsScreen)));
    expect(container.read(uniNotificationsPageProvider), uniListPageSize);
    expect(find.text('Load more'), findsOneWidget);

    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();

    expect(
        container.read(uniNotificationsPageProvider), uniListPageSize * 2);
  });

  testWidgets('the reports list offers Load more when the window is full',
      (tester) async {
    _tallView(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          uniReportsProvider.overrideWith((ref) async =>
              [for (var i = 0; i < uniListPageSize; i++) _report(i)]),
        ],
        child: MaterialApp(
          theme: buildUniTheme(),
          locale: const Locale('en'),
          supportedLocales: kUniSupportedLocales,
          localizationsDelegates: kUniLocalizationsDelegates,
          home: const Scaffold(body: AdminReportsTab()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
        tester.element(find.byType(AdminReportsTab)));
    expect(find.text('Load more'), findsOneWidget);

    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(container.read(uniReportsPageProvider), uniListPageSize * 2);
  });
}
