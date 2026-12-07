import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/uni/models.dart';
import 'package:fantasy_kl/uni/more/more_screen.dart';
import 'package:fantasy_kl/uni/providers.dart';
import 'package:fantasy_kl/uni/theme.dart';

/// Regression guard for "admin panel shows up in a normal account": signing out
/// and into another account must refresh *every* manager-scoped cache, not just
/// the squad. Before the fix the profile / admin-flag / team-name providers were
/// never invalidated and kept serving the previous user's values.
void main() {
  test('invalidateUniUserData refreshes every user-scoped provider', () {
    var email = 0;
    var team = 0;
    var profile = 0;
    var admin = 0;
    var squad = 0;
    var members = 0;
    var transfers = 0;

    final container = ProviderContainer(
      overrides: [
        uniEmailProvider.overrideWith((ref) {
          email++;
          return 'admin@admin.com';
        }),
        uniTeamNameProvider.overrideWith((ref) {
          team++;
          return 'Admin FC';
        }),
        uniProfileProvider.overrideWith((ref) async {
          profile++;
          return null;
        }),
        uniIsAdminProvider.overrideWith((ref) async {
          admin++;
          return true;
        }),
        uniSquadProvider.overrideWith((ref) async {
          squad++;
          return null;
        }),
        uniMembershipsProvider.overrideWith((ref) async {
          members++;
          return const <UniLeagueMember>[];
        }),
        uniTransfersProvider.overrideWith((ref, id) async {
          transfers++;
          return const <UniTransfer>[];
        }),
      ],
    );
    addTearDown(container.dispose);

    void readAll() {
      container.read(uniEmailProvider);
      container.read(uniTeamNameProvider);
      container.read(uniProfileProvider);
      container.read(uniIsAdminProvider);
      container.read(uniSquadProvider);
      container.read(uniMembershipsProvider);
      container.read(uniTransfersProvider('squad-1'));
    }

    readAll();
    expect([email, team, profile, admin, squad, members, transfers],
        [1, 1, 1, 1, 1, 1, 1]);

    invalidateUniUserData(container.invalidate);

    readAll();
    expect(
      [email, team, profile, admin, squad, members, transfers],
      [2, 2, 2, 2, 2, 2, 2],
      reason: 'a new sign-in must not reuse the previous manager\'s cache',
    );
  });

  testWidgets('a regular account never shows the Admin panel link',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          uniSquadProvider.overrideWith((ref) async => null),
          uniTeamNameProvider.overrideWith((ref) => 'Normal FC'),
          uniEmailProvider.overrideWith((ref) => 'user@uni.edu'),
          uniProfileProvider.overrideWith((ref) async => null),
          uniIsAdminProvider.overrideWith((ref) async => false),
        ],
        child: MaterialApp(
          theme: buildUniTheme(),
          themeMode: ThemeMode.dark,
          home: const Scaffold(body: MoreScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Admin Panel'), findsNothing);
    expect(find.text('ADMIN'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
