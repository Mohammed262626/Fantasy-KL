import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/admin/admin_providers.dart';
import 'package:fantasy_kl/admin/pages/managers_page.dart';
import 'package:fantasy_kl/admin/pages/reports_page.dart';
import 'package:fantasy_kl/core/theme.dart';

final _managers = <Map<String, dynamic>>[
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

final _reports = <Map<String, dynamic>>[
  {
    'id': 'r1',
    'subject': 'Lineup issue',
    'message': 'Cannot save team',
    'email': 'sara@example.com',
    'team_name': 'Sara United',
    'status': 'open',
    'created_at': '2026-12-20T10:00:00Z',
  },
  {
    'id': 'r2',
    'subject': 'Points question',
    'message': 'Captain doubled?',
    'email': 'ali@example.com',
    'team_name': 'Al Noor FC',
    'status': 'resolved',
    'created_at': '2026-12-19T10:00:00Z',
  },
];

Widget _wrap(Widget child, List<Override> overrides) => ProviderScope(
  overrides: overrides,
  child: MaterialApp(
    theme: buildKamsaTheme(),
    home: Scaffold(body: child),
  ),
);

List<Map<String, dynamic>> _filter(
  List<Map<String, dynamic>> rows,
  String query,
) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return rows;
  return rows.where((r) {
    final email = ((r['email'] as String?) ?? '').toLowerCase();
    final team = ((r['team_name'] as String?) ?? '').toLowerCase();
    return email.contains(q) || team.contains(q);
  }).toList();
}

void main() {
  testWidgets('managers page searches by email and team name', (tester) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(const ManagersPage(), [
        adminManagersProvider.overrideWith((ref) async {
          final q = ref.watch(adminManagersSearchProvider);
          return _filter(_managers, q);
        }),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text('ابحث بالبريد الإلكتروني أو اسم الفريق…'), findsOneWidget);
    expect(find.text('Sara United · sara@example.com'), findsOneWidget);
    expect(find.text('Al Noor FC · ali@example.com'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'sara@example');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Sara United · sara@example.com'), findsOneWidget);
    expect(find.text('Al Noor FC · ali@example.com'), findsNothing);

    await tester.enterText(find.byType(TextField), 'al noor');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Al Noor FC · ali@example.com'), findsOneWidget);
    expect(find.text('Sara United · sara@example.com'), findsNothing);

    await tester.enterText(find.byType(TextField), 'nobody');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('لا يوجد مدراء يطابقون البحث.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reports page searches by reporter email and team name', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(const ReportsPage(), [
        adminReportsProvider.overrideWith((ref) async {
          final q = ref.watch(adminReportsSearchProvider);
          return _filter(_reports, q);
        }),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text('ابحث بالبريد الإلكتروني أو اسم الفريق…'), findsOneWidget);
    expect(
      find.textContaining('Sara United · sara@example.com'),
      findsOneWidget,
    );
    expect(find.textContaining('Al Noor FC · ali@example.com'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'sara@example');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Lineup issue'), findsOneWidget);
    expect(find.text('Points question'), findsNothing);

    await tester.enterText(find.byType(TextField), 'al noor');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Points question'), findsOneWidget);
    expect(find.text('Lineup issue'), findsNothing);

    await tester.enterText(find.byType(TextField), 'nobody');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('لا توجد بلاغات تطابق البحث.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
