import 'dart:io';

import 'package:fantasy_kl/core/models.dart';
import 'package:fantasy_kl/features/pitch/player_picker_sheet.dart';
import 'package:fantasy_kl/features/home/home_providers.dart';
import 'package:fantasy_kl/features/pitch/pitch_providers.dart';
import 'package:fantasy_kl/features/pitch/squad_list_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

FPlayer _p(String id, String name, String pos, {String batch = 'B30'}) => FPlayer(
      id: id,
      name: name,
      position: pos,
      price: 6.0,
      status: 'available',
      teamName: 'دفعة ${batch.substring(1)}',
      teamShort: batch,
    );

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await _loadFonts();
    await Supabase.initialize(
      url: 'http://127.0.0.1:54321',
      anonKey: 'test-anon-key', // ignore: deprecated_member_use
      authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage()),
    );
  });

  final squad = [
    FSquadPlayer(playerId: 'g1', purchasedPrice: 4.5, player: _p('g1', 'قصي فتح الرحمن', 'GK')),
    FSquadPlayer(playerId: 'd1', purchasedPrice: 5.0, player: _p('d1', 'محمد بشير', 'DEF')),
    FSquadPlayer(playerId: 'm1', purchasedPrice: 6.5, player: _p('m1', 'آصف عبد الله', 'MID', batch: 'B34')),
    FSquadPlayer(playerId: 'f1', purchasedPrice: 8.0, player: _p('f1', 'فارس عبد السلام', 'FWD', batch: 'B35')),
    FSquadPlayer(playerId: 'm2', purchasedPrice: 5.5, player: _p('m2', 'بديل وسط', 'MID', batch: 'B33')),
  ];

  Future<void> pumpList(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          playerSeasonPointsProvider.overrideWith((ref) async => {'m1': 12}),
          teamNextFixtureProvider
              .overrideWith((ref) async => const <String, ({String opp, bool home})>{}),
          latestGwResultProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                SquadListTab(
                  squad: squad,
                  starterIds: const ['g1', 'd1', 'm1', 'f1'],
                  benchIds: const ['m2'],
                  captainId: 'm1',
                  viceId: 'd1',
                  bank: 12.5,
                  freeTransfers: 2,
                  onOpen: (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('squad list groups by position and shows the numbers', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await pumpList(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('حراسة المرمى'), findsOneWidget);
    expect(find.text('الدفاع'), findsOneWidget);
    expect(find.text('الوسط'), findsOneWidget);
    expect(find.text('الهجوم'), findsOneWidget);
    expect(find.text('البدلاء'), findsOneWidget);
    expect(find.text('قصي فتح الرحمن'), findsOneWidget);
    expect(find.text('آصف عبد الله'), findsOneWidget);
    // captain tag + points
    expect(find.text('C'), findsOneWidget);
    expect(find.text('12 نقطة'), findsOneWidget);
  });

  Future<void> openPicker(WidgetTester tester, Future<String?> Function(FPlayer) onPicked) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          playersProvider.overrideWith((ref) async => [
                _p('x1', 'لاعب متاح', 'MID'),
              ]),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => PlayerPickerSheet(
                      squad: const [],
                      position: 'MID',
                      onPicked: onPicked,
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('picker closes itself when the add succeeds', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await openPicker(tester, (_) async => null);
    await tester.tap(find.text('لاعب متاح'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('لاعب متاح'), findsNothing, reason: 'sheet must close on success');
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('picker stays open and explains a rejected add', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await openPicker(tester, (_) async => 'الميزانية ما تكفي');
    await tester.tap(find.text('لاعب متاح'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('الميزانية ما تكفي'), findsOneWidget);
    expect(find.text('لاعب متاح'), findsOneWidget, reason: 'sheet stays open on failure');
  });
}

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final path in files) {
      final bytes = await File(path).readAsBytes();
      loader.addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
    }
    await loader.load();
  }

  await load('Tajawal', [
    'assets/fonts/Tajawal-Regular.ttf',
    'assets/fonts/Tajawal-Bold.ttf',
    'assets/fonts/Tajawal-Black.ttf',
  ]);
  await load('BebasNeue', ['assets/fonts/BebasNeue-Regular.ttf']);
}