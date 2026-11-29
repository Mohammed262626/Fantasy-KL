import 'dart:io';

import 'package:fantasy_kl/core/models.dart';
import 'package:fantasy_kl/features/home/home_providers.dart';
import 'package:fantasy_kl/features/home/home_screen.dart';
import 'package:fantasy_kl/features/pitch/pitch_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

FGameweek _gw({required bool published}) => FGameweek(
      id: 'gw1',
      number: 3,
      title: 'الجولة 3',
      deadlineAt: DateTime.now().add(const Duration(days: 2, hours: 5)),
      isPublished: published,
      publishedAt: published ? DateTime.now() : null,
    );

FPlayer _player(String id, String name, {String status = 'available'}) => FPlayer(
      id: id,
      name: name,
      position: 'MID',
      price: 6.5,
      status: status,
      teamName: 'دفعة 29',
      teamShort: 'B29',
    );

FSquadPlayer _squadPlayer(FPlayer p) =>
    FSquadPlayer(playerId: p.id, purchasedPrice: p.price, player: p);

/// Loads the real bundled TTFs so text metrics match a device (the default
/// test font is a wide placeholder and would fake overflows).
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

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await _loadFonts();
    await Supabase.initialize(
      url: 'http://127.0.0.1:54321',
      anonKey: 'test-anon-key', // ignore: deprecated_member_use
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
      ),
    );
  });

  Future<void> pumpHome(WidgetTester tester, {required bool published}) async {
    final entry = FEntry(id: 'e1', name: 'فريقي', totalPoints: 42, bank: 1);
    final squad = [_squadPlayer(_player('p1', 'لاعب أول'))];
    final fixtures = [
      FFixture(
        id: 'f1',
        homeName: 'دفعة 29',
        homeShort: 'B29',
        awayName: 'دفعة 30',
        awayShort: 'B30',
        kickoffAt: DateTime.now().add(const Duration(days: 1)),
        venue: 'ملعب كسلا',
        status: 'scheduled',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          entryProvider.overrideWith((ref) async => entry),
          gameweeksProvider.overrideWith((ref) async => [_gw(published: published)]),
          squadProvider('e1').overrideWith((ref) => Stream.value(squad)),
          leaderboardProvider.overrideWith((ref) async => [
                LBRow(
                  entryId: 'e1',
                  userId: 'u1',
                  displayName: 'أنا',
                  teamName: 'فريقي',
                  batch: '29',
                  totalPoints: 42,
                  overallRank: 7,
                ),
              ]),
          myProfileProvider.overrideWith((ref) async => {
                'display_name': 'د. أحمد',
                'username': 'ahmed',
                'batch': '29',
              }),
          latestGwResultProvider.overrideWith((ref) async => null),
          myLineupProvider.overrideWith((ref) async => null),
          playersProvider.overrideWith((ref) async => [_player('p1', 'لاعب أول')]),
          gwFixturesProvider('gw1').overrideWith((ref) async => fixtures),
        ],
        child: const MaterialApp(
          locale: Locale('ar'),
          home: Scaffold(body: HomeTab()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('home renders the countdown, stats and tickets', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await pumpHome(tester, published: false);

    expect(tester.takeException(), isNull);
    expect(find.textContaining('باقي للإقفال'), findsOneWidget);
    expect(find.text('قيمة الفريق'), findsOneWidget);
    expect(find.textContaining('تذاكر'), findsOneWidget);
  });

  testWidgets('locked + published state renders without exceptions', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await pumpHome(tester, published: true);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow phone (320px) does not overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await pumpHome(tester, published: false);
    expect(tester.takeException(), isNull);
  });
}
