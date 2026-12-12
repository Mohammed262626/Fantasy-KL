import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/uni/models.dart';
import 'package:fantasy_kl/uni/providers.dart';
import 'package:fantasy_kl/uni/squad/squad_screen.dart';
import 'package:fantasy_kl/uni/theme.dart';

UniClub _club(String id, String short, String name) => UniClub(
      id: id,
      name: name,
      shortName: short,
      color: const Color(0xFFBF5520),
    );

UniPlayer _player(String id, String name, String pos, double price, UniClub club) =>
    UniPlayer(
      id: id,
      clubId: club.id,
      name: name,
      position: pos,
      price: price,
      club: club,
    );

List<UniPlayer> _players() {
  final a = _club('c1', 'B30', 'Club A');
  final b = _club('c2', 'B33', 'Club B');
  return [
    _player('p1', 'Alpha GK', 'GK', 4.0, a),
    _player('p2', 'Bravo DEF', 'DEF', 4.5, a),
    _player('p3', 'Charlie MID', 'MID', 5.0, a),
    _player('p4', 'Delta FWD', 'FWD', 15.0, a),
    _player('p5', 'Echo MID', 'MID', 6.0, b),
    _player('p6', 'Foxtrot MID', 'MID', 6.0, a),
  ];
}

Future<void> _pump(WidgetTester tester, List<UniPlayer> players,
    {Size size = const Size(400, 1400), bool admin = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        uniPlayersProvider.overrideWith((ref) async => players),
        uniTeamNameProvider.overrideWith((ref) => 'Test FC'),
        uniIsAdminProvider.overrideWith((ref) async => admin),
      ],
      child: MaterialApp(
        theme: buildUniTheme(),
        darkTheme: buildUniTheme(),
        themeMode: ThemeMode.dark,
        home: const SquadScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapRow(WidgetTester tester, String name) async {
  final finder = find.text(name);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('starts at 100.0m / 0 of 15 with a disabled confirm',
      (tester) async {
    await _pump(tester, _players(), size: const Size(320, 1400));

    expect(find.text('Squad Selection'), findsOneWidget);
    expect(find.text('£100.0m'), findsWidgets);
    expect(find.text('0/15'), findsOneWidget);
    expect(find.text('Player market'), findsOneWidget);
    expect(find.text('Pick 15 more players'), findsOneWidget);

    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('picking and unpicking updates the bank and counter',
      (tester) async {
    await _pump(tester, _players());

    await _tapRow(tester, 'Alpha GK');
    expect(find.text('1/15'), findsOneWidget);
    expect(find.text('£96.0m'), findsWidgets);
    expect(find.text('PICKED'), findsOneWidget);
    expect(find.text('Pick 14 more players'), findsOneWidget);

    await _tapRow(tester, 'Alpha GK');
    expect(find.text('0/15'), findsOneWidget);
    expect(find.text('£100.0m'), findsWidgets);
    expect(find.text('PICKED'), findsNothing);
  });

  testWidgets('allows four players from one club and blocks a fifth',
      (tester) async {
    await _pump(tester, _players());

    await _tapRow(tester, 'Alpha GK');
    await _tapRow(tester, 'Bravo DEF');
    await _tapRow(tester, 'Charlie MID');
    await _tapRow(tester, 'Delta FWD');
    expect(find.text('4/15'), findsOneWidget);

    final extra = find.text('Foxtrot MID');
    await tester.ensureVisible(extra);
    await tester.tap(extra);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Max 4 players from one club.'), findsOneWidget);
    expect(find.text('4/15'), findsOneWidget);
  });

  testWidgets('removing a pick frees the club slot', (tester) async {
    await _pump(tester, _players());

    await _tapRow(tester, 'Alpha GK');
    await _tapRow(tester, 'Bravo DEF');
    await _tapRow(tester, 'Charlie MID');
    await _tapRow(tester, 'Charlie MID');

    await _tapRow(tester, 'Delta FWD');
    expect(find.text('3/15'), findsOneWidget);
  });

  testWidgets('admin sees the panel shortcut on the squad screen',
      (tester) async {
    await _pump(tester, _players(), admin: true);
    expect(find.byIcon(Icons.admin_panel_settings), findsOneWidget);
  });

  testWidgets('managers do not see the panel shortcut', (tester) async {
    await _pump(tester, _players());
    expect(find.byIcon(Icons.admin_panel_settings), findsNothing);
  });
}