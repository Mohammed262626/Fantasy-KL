import 'dart:io';

import 'package:fantasy_kl/core/models.dart';
import 'package:fantasy_kl/core/theme.dart';
import 'package:fantasy_kl/features/pitch/pitch_providers.dart';
import 'package:fantasy_kl/features/pitch/squad_builder_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The first-time squad builder: renders the FFM board, stages picks locally,
/// lets a mispick be removed, blocks an incomplete confirm and can auto-fill.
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

  FGameweek gw() => FGameweek(
        id: 'gw1',
        number: 1,
        title: 'الجولة 1',
        deadlineAt: DateTime.now().add(const Duration(days: 3)),
        isPublished: false,
      );

  FEntry entry() => FEntry(
        id: 'e1',
        name: 'فريقي',
        totalPoints: 0,
        bank: 1,
      );

  /// 2 GK / 5 DEF / 5 MID / 3 FWD across 5 batches (max 3 each).
  List<FPlayer> market() {
    FPlayer p(String id, String name, String pos, String batch, double price) => FPlayer(
          id: id,
          name: name,
          position: pos,
          price: price,
          status: 'available',
          teamName: 'دفعة ${batch.substring(1)}',
          teamShort: batch,
        );
    return [
      p('g1', 'حارس أ', 'GK', 'B30', 4.5),
      p('g2', 'حارس ب', 'GK', 'B33', 4.5),
      p('d1', 'دفاع أ', 'DEF', 'B30', 4.5),
      p('d2', 'دفاع ب', 'DEF', 'B33', 4.5),
      p('d3', 'دفاع ج', 'DEF', 'B34', 4.5),
      p('d4', 'دفاع د', 'DEF', 'B35', 4.5),
      p('d5', 'دفاع هـ', 'DEF', 'B34', 4.5),
      p('m1', 'وسط أ', 'MID', 'B33', 5.0),
      p('m2', 'وسط ب', 'MID', 'B34', 5.0),
      p('m3', 'وسط ج', 'MID', 'B35', 5.0),
      p('m4', 'وسط د', 'MID', 'B30', 5.0),
      p('m5', 'وسط هـ', 'MID', 'B33', 5.0),
      p('f1', 'هجوم أ', 'FWD', 'B34', 6.0),
      p('f2', 'هجوم ب', 'FWD', 'B35', 6.0),
      p('f3', 'هجوم ج', 'FWD', 'B30', 6.0),
    ];
  }

  Future<void> pumpBuilder(
    WidgetTester tester, {
    List<FSquadPlayer> existing = const [],
    List<FPlayer>? players,
    Size size = const Size(390, 844),
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          entryProvider.overrideWith((ref) async => entry()),
          openGameweekProvider.overrideWith((ref) async => gw()),
          playersProvider.overrideWith((ref) async => players ?? market()),
          squadProvider('e1').overrideWith((ref) => Stream.value(existing)),
        ],
        child: MaterialApp(
          theme: buildKamsaTheme(Brightness.dark),
          locale: const Locale('ar'),
          home: const SquadBuilderScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('renders the 15 fixed slots on a fresh squad', (tester) async {
    await pumpBuilder(tester);

    expect(find.text('بناء الفريق'), findsOneWidget);
    // 11 starters + 4 substitutes
    expect(find.text('اختر لاعباً'), findsNWidgets(15));
    expect(find.text('0/15'), findsWidgets);
  });

  testWidgets('picking a player from the GK slot fills that slot', (tester) async {
    await pumpBuilder(tester);

    await tester.tap(find.text('اختر لاعباً').first);
    await tester.pumpAndSettle();

    // position-locked sheet
    expect(find.text('حراس المرمى'), findsOneWidget);
    await tester.tap(find.text('حارس أ'));
    await tester.pumpAndSettle();

    expect(find.text('حارس أ'), findsOneWidget);
    expect(find.text('اختر لاعباً'), findsNWidgets(14));
  });

  testWidgets('a staged pick can be removed before confirming (undo)', (tester) async {
    await pumpBuilder(tester);

    await tester.tap(find.text('اختر لاعباً').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حارس أ'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('حارس أ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إزالة من التشكيلة'));
    await tester.pumpAndSettle();

    expect(find.text('حارس أ'), findsNothing);
    expect(find.text('اختر لاعباً'), findsNWidgets(15));
  });

  testWidgets('confirming an incomplete team explains what is missing', (tester) async {
    await pumpBuilder(tester);

    await tester.tap(find.text('باقي 15'));
    await tester.pumpAndSettle();

    expect(find.text('باقي 15 لاعباً لإكمال الفريق'), findsOneWidget);
  });

  testWidgets('auto pick fills all 15 slots within budget', (tester) async {
    await pumpBuilder(tester);

    await tester.tap(find.text('تلقائي'));
    await tester.pumpAndSettle();

    expect(find.text('اختر لاعباً'), findsNothing);
    expect(find.text('تأكيد الفريق'), findsOneWidget);
    // budget stays positive: no negative bank anywhere
    expect(find.textContaining('-£'), findsNothing);
  });

  testWidgets('narrow phone (320px) renders a full squad without overflow', (tester) async {
    await pumpBuilder(tester, size: const Size(320, 640));

    await tester.tap(find.text('تلقائي'));
    await tester.pumpAndSettle();

    expect(find.text('اختر لاعباً'), findsNothing);
  });

  testWidgets('opening the builder with an existing squad routes back', (tester) async {
    final players = market();
    await pumpBuilder(
      tester,
      players: players,
      existing: [
        FSquadPlayer(
          playerId: 'g1',
          purchasedPrice: 4.5,
          player: players.first,
        ),
      ],
    );

    expect(find.textContaining('فريقك فيه 1 لاعباً'), findsOneWidget);
    expect(find.text('اختر لاعباً'), findsNothing);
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