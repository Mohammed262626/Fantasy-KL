import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/uni/admin/admin_reports_tab.dart';
import 'package:fantasy_kl/uni/providers.dart';
import 'package:fantasy_kl/uni/theme.dart';

final _all = <Map<String, dynamic>>[
  {
    'id': 'u1',
    'username': 'sara',
    'display_name': 'Sara FC',
    'batch': '30',
    'role': 'manager',
    'email': 'sara@example.com',
    'team_name': 'Sara United',
    'pending_reset': false,
  },
  {
    'id': 'u2',
    'username': 'ali',
    'display_name': 'Ali FC',
    'batch': '31',
    'role': 'manager',
    'email': 'ali@example.com',
    'team_name': 'Al Noor FC',
    'pending_reset': false,
  },
  {
    'id': 'u3',
    'username': 'omar',
    'display_name': 'Omar FC',
    'batch': '31',
    'role': 'manager',
    'email': 'omar@example.com',
    'team_name': null,
    'pending_reset': false,
  },
];

void main() {
  testWidgets('managers search filters by email and team name', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          uniReportsProvider.overrideWith(
            (ref) async => const <Map<String, dynamic>>[],
          ),
          uniManagersProvider.overrideWith((ref) async {
            final q = ref.watch(uniManagersSearchProvider).trim().toLowerCase();
            return _all.where((m) {
              if (q.isEmpty) return true;
              final email = ((m['email'] as String?) ?? '').toLowerCase();
              final team = ((m['team_name'] as String?) ?? '').toLowerCase();
              return email.contains(q) || team.contains(q);
            }).toList();
          }),
        ],
        child: MaterialApp(
          theme: buildUniTheme(),
          darkTheme: buildUniTheme(),
          themeMode: ThemeMode.dark,
          home: const Scaffold(body: AdminReportsTab()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(AdminReportsTab),
        matching: find.text('Managers'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Search by email or team name…'), findsOneWidget);
    expect(find.text('Sara United · sara@example.com'), findsOneWidget);
    expect(find.text('Al Noor FC · ali@example.com'), findsOneWidget);

    final field = find.byType(TextField);
    await tester.enterText(field, 'sara@example');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('Sara United · sara@example.com'), findsOneWidget);
    expect(find.text('Al Noor FC · ali@example.com'), findsNothing);

    await tester.enterText(field, 'al noor');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('Al Noor FC · ali@example.com'), findsOneWidget);
    expect(find.text('Sara United · sara@example.com'), findsNothing);

    await tester.enterText(field, 'nobody');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('No managers match your search.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
