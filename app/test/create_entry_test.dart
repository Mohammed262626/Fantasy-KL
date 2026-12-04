import 'dart:io';

import 'package:fantasy_kl/core/models.dart';
import 'package:fantasy_kl/core/paper_theme.dart';
import 'package:fantasy_kl/core/theme.dart';
import 'package:fantasy_kl/features/home/home_providers.dart';
import 'package:fantasy_kl/features/pitch/pitch_providers.dart';
import 'package:fantasy_kl/features/pitch/pitch_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Guards the "screen turns black when I create a team" report:
/// with no entry the pitch shows the create CTA, the dialog must be a readable
/// paper sheet (never the night surface = near-black), and an entry with an
/// empty squad must render without throwing.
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

  Future<void> pumpPitch(
    WidgetTester tester, {
    required FEntry? entry,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          entryProvider.overrideWith((ref) async => entry),
          gameweeksProvider.overrideWith((ref) async => [gw()]),
          currentGameweekProvider.overrideWith((ref) async => gw()),
          openGameweekProvider.overrideWith((ref) async => gw()),
          playersProvider.overrideWith((ref) async => const <FPlayer>[]),
          myProfileProvider.overrideWith((ref) async => {
                'display_name': 'د. تجربة',
                'username': 'test',
                'batch': 'B30',
              }),
          chipUsageProvider.overrideWith((ref) async => null),
          gwTransferLogProvider.overrideWith((ref) async => null),
          playerSeasonPointsProvider.overrideWith((ref) async => const <String, int>{}),
          teamNextFixtureProvider
              .overrideWith((ref) async => const <String, ({String opp, bool home})>{}),
          squadProvider(entry?.id ?? 'none')
              .overrideWith((ref) => Stream.value(const <FSquadPlayer>[])),
          lineupDraftProvider((entryId: entry?.id ?? 'none', gwId: 'gw1'))
              .overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: buildKamsaTheme(Brightness.dark),
          locale: const Locale('ar'),
          home: const Scaffold(body: PitchScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('no entry: create CTA opens a readable paper dialog', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await pumpPitch(tester, entry: null);
    expect(tester.takeException(), isNull);
    expect(find.text('أنشئ فريقك أولاً'), findsOneWidget);

    await tester.tap(find.text('إنشاء الفريق'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('أنشئ فريقك'), findsOneWidget);
    expect(find.byType(AutofillGroup), findsNothing); // sanity: no stray editor

    // the sheet must not be the near-black night surface
    final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
    final bg = dialog.backgroundColor!;
    final page = P.paper;
    expect(bg.computeLuminance(), greaterThan(page.computeLuminance()),
        reason: 'dialog surface must sit above the page in night mode');
  });

  testWidgets('dismissing the dialog keeps the screen alive', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await pumpPitch(tester, entry: null);
    await tester.tap(find.text('إنشاء الفريق'));
    await tester.pumpAndSettle();

    // cancel: the controller used to be disposed while the route was still
    // animating out, which took the whole screen down (black screen)
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('أنشئ فريقك أولاً'), findsOneWidget);
  });

  testWidgets('submitting the dialog closes it and keeps the page alive', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await pumpPitch(tester, entry: null);
    await tester.tap(find.text('إنشاء الفريق'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'فريق التجربة');
    await tester.tap(find.text('إنشاء'));
    // the network call fails in tests; the page must stay mounted and readable
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(PitchScreen), findsOneWidget);
  });

  testWidgets('entry with an empty squad renders without throwing', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final entry = FEntry(id: 'e1', name: 'فريقي', totalPoints: 0, bank: 1);
    await pumpPitch(tester, entry: entry);

    expect(tester.takeException(), isNull);
    expect(find.text('أنشئ فريقك أولاً'), findsNothing);
  });
}
/// Real bundled fonts: the default test font is much wider and fabricates
/// overflows that never happen on a device.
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
