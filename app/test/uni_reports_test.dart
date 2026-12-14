import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:fantasy_kl/l10n/app_strings.dart';
import 'package:fantasy_kl/uni/more/report_problem.dart';
import 'package:fantasy_kl/uni/providers.dart';

/// A tiny router so the screen's `context.pop()` has somewhere to go.
GoRouter _router() => GoRouter(
      initialLocation: '/report',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('home'))),
        GoRoute(
          path: '/report',
          builder: (_, _) => const ReportProblemScreen(),
        ),
      ],
    );

Future<void> _pump(
  WidgetTester tester, {
  required UniReportSender sender,
  required List<Uri> opened,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        uniEmailProvider.overrideWithValue('tester@kamsa.test'),
        uniReportSenderProvider.overrideWithValue(sender),
        uniUrlOpenerProvider.overrideWithValue((uri) async {
          opened.add(uri);
          return true;
        }),
      ],
      child: MaterialApp.router(
        locale: const Locale('en'),
        supportedLocales: kUniSupportedLocales,
        localizationsDelegates: kUniLocalizationsDelegates,
        routerConfig: _router(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('saves the report and opens a WhatsApp chat to the admins',
      (tester) async {
    String? sentMessage;
    String? sentSubject;
    String? sentPlatform;
    final opened = <Uri>[];

    await _pump(
      tester,
      sender: ({
        required String subject,
        required String message,
        String? appVersion,
        String? platform,
      }) async {
        sentSubject = subject;
        sentMessage = message;
        sentPlatform = platform;
      },
      opened: opened,
    );

    await tester.enterText(
        find.byType(TextField).last, 'The score on my match card is wrong');
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();

    expect(sentSubject, '');
    expect(sentMessage, 'The score on my match card is wrong');
    expect(sentPlatform, isNotNull);

    // The chat opens on WhatsApp with the report pre-filled.
    expect(opened, hasLength(1));
    final uri = opened.single;
    expect(uri.host, 'wa.me');
    expect(uri.path, '/249967827496');
    expect(uri.queryParameters['text'], contains('The score on my match card is wrong'));
    expect(uri.queryParameters['text'], contains('tester@kamsa.test'));
  });

  testWidgets('a too-short message is refused before anything is sent',
      (tester) async {
    var called = false;
    final opened = <Uri>[];

    await _pump(
      tester,
      sender: ({
        required String subject,
        required String message,
        String? appVersion,
        String? platform,
      }) async {
        called = true;
      },
      opened: opened,
    );

    await tester.enterText(find.byType(TextField).last, 'ok');
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();

    expect(called, isFalse);
    expect(opened, isEmpty);
    expect(find.text('Please describe the problem in a few words.'),
        findsOneWidget);
  });

  testWidgets('the server spam limit is shown as a friendly message',
      (tester) async {
    final opened = <Uri>[];

    await _pump(
      tester,
      sender: ({
        required String subject,
        required String message,
        String? appVersion,
        String? platform,
      }) async {
        throw const PostgrestException(message: 'too_many_reports');
      },
      opened: opened,
    );

    await tester.enterText(
        find.byType(TextField).last, 'Please look into this problem');
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();

    expect(find.text('You have reached the limit of 3 reports an hour.'),
        findsOneWidget);
    expect(opened, isEmpty);
  });
}
