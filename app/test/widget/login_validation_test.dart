import 'package:fantasy_kl/features/auth/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpLogin(WidgetTester tester) async {
    // Wide surface: the test font (Ahem) is much wider than Cairo, so a
    // phone-sized viewport would report false overflow on long Arabic rows.
    tester.view.physicalSize = const Size(2400, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pumpAndSettle();
  }

  Finder loginButton() => find.widgetWithText(FilledButton, 'تسجيل الدخول');

  testWidgets('empty submit shows both validation messages', (tester) async {
    await pumpLogin(tester);

    await tester.tap(loginButton());
    await tester.pump();

    expect(find.text('مطلوب'), findsOneWidget);
    expect(find.text('٦ أحرف على الأقل'), findsOneWidget);
  });

  testWidgets('valid email with a short password keeps the password error',
      (tester) async {
    await pumpLogin(tester);

    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(2));

    await tester.enterText(fields.first, 'momo@kamsa.test');
    await tester.enterText(fields.last, '123');
    await tester.tap(loginButton());
    await tester.pump();

    expect(find.text('مطلوب'), findsNothing);
    expect(find.text('٦ أحرف على الأقل'), findsOneWidget);
  });

  testWidgets('remembered email is prefilled', (tester) async {
    SharedPreferences.setMockInitialValues({
      'remember_login': true,
      'login_email': 'demo_1@kamsa.test',
    });
    await pumpLogin(tester);

    final first = tester.widget<TextFormField>(find.byType(TextFormField).first);
    expect(first.controller?.text, 'demo_1@kamsa.test');
  });

  testWidgets('forgot-password shows the contact message', (tester) async {
    await pumpLogin(tester);

    await tester.tap(find.text('نسيت الرمز؟'));
    await tester.pump();

    expect(find.text('تواصل مع الإدارة لاستعادة الدخول'), findsOneWidget);
  });

  testWidgets('guest button shows the coming-soon message', (tester) async {
    await pumpLogin(tester);

    final guest = find.text('مشاهدة الترتيب قريباً');
    await tester.ensureVisible(guest);
    await tester.tap(guest);
    await tester.pump();

    expect(find.text('الدخول كزائر — قريباً في نسخة قادمة'), findsOneWidget);
  });

  testWidgets('sign-up mode toggles the primary CTA label', (tester) async {
    await pumpLogin(tester);

    await tester.tap(find.text('ليس لدي حساب؟ إنشاء حساب جديد'));
    await tester.pump();

    expect(find.widgetWithText(FilledButton, 'إنشاء حساب جديد'), findsOneWidget);
    expect(find.text('تسجيل الدخول (لدي حساب بالفعل)'), findsOneWidget);
  });
}