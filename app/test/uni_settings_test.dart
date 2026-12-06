import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fantasy_kl/uni/settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('settings default to on', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final settings = await container.read(uniSettingsProvider.future);
    expect(settings.autoUpdate, isTrue);
    expect(settings.rememberSession, isTrue);
  });

  test('switches persist to SharedPreferences', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await container.read(uniSettingsProvider.future);
    await container.read(uniSettingsProvider.notifier).setAutoUpdate(false);
    await container.read(uniSettingsProvider.notifier).setRememberSession(false);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(kUniAutoUpdateKey), isFalse);
    expect(prefs.getBool(kUniRememberSessionKey), isFalse);

    final settings = container.read(uniSettingsProvider).value!;
    expect(settings.autoUpdate, isFalse);
    expect(settings.rememberSession, isFalse);
  });

  test('readRememberSession respects the stored flag', () async {
    SharedPreferences.setMockInitialValues({kUniRememberSessionKey: false});
    expect(await readRememberSession(), isFalse);

    SharedPreferences.setMockInitialValues({kUniRememberSessionKey: true});
    expect(await readRememberSession(), isTrue);
  });
}