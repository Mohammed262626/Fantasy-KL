import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:fantasy_kl/uni/admin/admin_reports_tab.dart';
import 'package:fantasy_kl/uni/auth/auth_screen.dart';
import 'package:fantasy_kl/uni/auth/change_password_screen.dart';
import 'package:fantasy_kl/uni/providers.dart';
import 'package:fantasy_kl/uni/theme.dart';

void main() {
  testWidgets('Forgot password e-mails a reset link, with WhatsApp as fallback',
      (tester) async {
    final opened = <Uri>[];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          uniUrlOpenerProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return true;
          }),
        ],
        child: MaterialApp(home: const AuthScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'me@kamsa.test');
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();

    // A reset e-mail is sent (no Supabase instance in tests, so the call is a
    // no-op) and the sheet confirms it, offering WhatsApp as a fallback.
    expect(find.text('Check your email'), findsOneWidget);
    expect(
      find.text('A password reset link was sent to me@kamsa.test.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Message on WhatsApp'));
    await tester.pumpAndSettle();

    expect(opened, hasLength(1));
    final uri = opened.single;
    expect(uri.host, 'wa.me');
    expect(uri.path, '/249967827496');
    expect(uri.queryParameters['text'], contains('me@kamsa.test'));
  });

  testWidgets('forgot password asks for the e-mail first', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AuthScreen())),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();

    expect(
      find.text('Enter your email first, then tap "Forgot password".'),
      findsOneWidget,
    );
  });

  testWidgets('a temporary password must be replaced before the app opens',
      (tester) async {
    String? saved;
    final router = GoRouter(
      initialLocation: '/change-password',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('home')),
        ),
        GoRoute(
          path: '/change-password',
          builder: (_, _) => const ChangePasswordScreen(),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          uniPasswordChangerProvider.overrideWithValue((pw) async {
            saved = pw;
          }),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    // Too short.
    await tester.enterText(find.byType(TextFormField).first, '123');
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();
    expect(saved, isNull);
    expect(find.text('At least 6 characters.'), findsOneWidget);

    // Mismatch.
    await tester.enterText(find.byType(TextFormField).first, 'secret8');
    await tester.enterText(find.byType(TextFormField).last, 'different');
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();
    expect(saved, isNull);
    expect(find.text('The passwords do not match.'), findsOneWidget);

    // A matching pair saves and moves on.
    await tester.enterText(find.byType(TextFormField).last, 'secret8');
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();
    expect(saved, 'secret8');
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('an admin issues a one-time password for a manager',
      (tester) async {
    String? resetFor;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          uniReportsProvider
              .overrideWith((ref) async => const <Map<String, dynamic>>[]),
          uniManagersProvider.overrideWith((ref) async => [
                {
                  'id': 'u1',
                  'username': 'sara',
                  'display_name': 'Sara FC',
                  'batch': '30',
                  'role': 'manager',
                  'pending_reset': false,
                },
              ]),
          uniPasswordResetSenderProvider.overrideWithValue((id) async {
            resetFor = id;
            return 'Ab3dEf7GhJ';
          }),
        ],
        child: MaterialApp(
          theme: buildUniTheme(),
          home: const Scaffold(body: AdminReportsTab()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The reset lives in the Managers sub-tab inside Reports.
    expect(find.text('No reports yet.'), findsOneWidget);
    await tester.tap(find.text('Managers'));
    await tester.pumpAndSettle();
    expect(find.text('Sara FC'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.key_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Issue a temporary password?'), findsOneWidget);

    await tester.tap(find.text('Issue password'));
    await tester.pumpAndSettle();

    expect(resetFor, 'u1');
    expect(find.text('Temporary password'), findsOneWidget);
    expect(find.text('Ab3dEf7GhJ'), findsOneWidget);
  });
}
