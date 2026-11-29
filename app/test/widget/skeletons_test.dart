import 'package:fantasy_kl/core/app_info.dart';
import 'package:fantasy_kl/core/skeleton.dart';
import 'package:fantasy_kl/core/skeleton_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpSkeleton(WidgetTester tester, Widget skeleton) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: skeleton),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
  }

  final skeletons = <String, Widget>{
    'home': const HomeSkeleton(),
    'pitch': const PitchSkeleton(),
    'transfers': const TransfersSkeleton(),
    'standings': const StandingsSkeleton(),
    'profile': const ProfileSkeleton(),
    'rules': const RulesSkeleton(),
  };

  for (final entry in skeletons.entries) {
    testWidgets('${entry.key} skeleton renders without overflow',
        (tester) async {
      await pumpSkeleton(tester, entry.value);

      expect(find.byType(KamsaSkeleton), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Dispose the shimmer controller.
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('skeleton shimmer is disabled with reduced motion',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(body: HomeSkeleton()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(ShaderMask), findsNothing);
    expect(find.byType(SkeletonBox), findsWidgets);

    await tester.pumpWidget(const SizedBox());
  });

  test('version label formats versionName and build number', () async {
    PackageInfo.setMockInitialValues(
      appName: 'KaMSA Fantasy KL',
      packageName: 'com.kamsa.fantasy_kl',
      version: '1.1.1',
      buildNumber: '5',
      buildSignature: '',
    );

    final info = await PackageInfo.fromPlatform();
    expect(appVersionLabel(info), '1.1.1 (5)');
  });
}