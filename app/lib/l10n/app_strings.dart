// University Fantasy League — UI strings (English + Arabic).
//
// English is the source of truth: the app is written in English and shows it
// as-is. Arabic is a lookup table keyed by the English string, so a missing
// translation always falls back to readable English instead of a raw key.
//
//   Text(s.t('Home'))
//
// The app is LTR in English and RTL in Arabic — Flutter flips direction from
// the active locale through [GlobalWidgetsLocalizations], so nothing here has
// to manage direction manually.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

const List<Locale> kUniSupportedLocales = [Locale('en'), Locale('ar')];

/// Human labels for the two UI languages, for the settings picker.
const Map<String, String> kUniLanguageNames = {
  'en': 'English',
  'ar': 'العربية',
};

class AppStrings {
  const AppStrings(this.locale);

  final Locale locale;

  static const LocalizationsDelegate<AppStrings> delegate =
      _AppStringsDelegate();

  /// The active strings, or a plain English instance when no delegate is
  /// registered (widget tests, preview harnesses). English is the source
  /// language, so this always degrades to readable text.
  static AppStrings of(BuildContext context) =>
      Localizations.of<AppStrings>(context, AppStrings) ??
      const AppStrings(Locale('en'));

  bool get isArabic => locale.languageCode == 'ar';

  /// Translate an English source string. Unknown keys fall back to English.
  String t(String en) => isArabic ? (_ar[en] ?? en) : en;

  /// `A password reset link was sent to <email>.`
  String resetLinkSent(String email) => isArabic
      ? 'أُرسل رابط إعادة تعيين كلمة المرور إلى $email.'
      : 'A password reset link was sent to $email.';

  /// "Batch <b>" chip / league label.
  String batch(String b) => isArabic ? 'دفعة $b' : 'Batch $b';

  /// Normalises any stored batch string to a readable label:
  /// `33` / `Batch 33` -> "Batch 33", while "كادر" is left as-is.
  String batchLabel(String raw) {
    final v = raw.trim();
    if (v.isEmpty) return v;
    final m = RegExp(r'^[Bb]atch\s+(.*)$').firstMatch(v);
    if (m != null) return batch(m.group(1)!);
    if (RegExp(r'^\d+$').hasMatch(v)) return batch(v);
    return v;
  }

  /// "No results in Batch <b> yet."
  String noResultsInBatch(String b) => isArabic
      ? 'لا توجد نتائج في دفعة $b بعد.'
      : 'No results in Batch $b yet.';

  static const Map<String, String> _ar = {
    // ---- bottom nav ----
    'Home': 'الرئيسية',
    'Leagues': 'الدوريات',
    'Fixtures': 'المباريات',
    'Feed': 'الأخبار',
    'More': 'المزيد',

    // ---- more / settings ----
    'Account & league info': 'معلومات الحساب والدوري',
    'Rules & scoring': 'القوانين والاحتساب',
    'FPL-style scoring for the university league.':
        'احتساب على طريقة الفانتازي لدوري الجامعة.',
    'Admin Panel': 'لوحة الإدارة',
    'Automatic updates': 'التحديث التلقائي',
    'Check for a new version every time the app opens.':
        'التحقق من إصدار جديد عند كل فتح للتطبيق.',
    'Keep me signed in': 'أبقني مسجّلاً',
    'Takes effect the next time the app starts.':
        'يسري عند تشغيل التطبيق في المرة القادمة.',
    'Appearance': 'المظهر',
    'Language': 'اللغة',
    'System': 'النظام',
    'Light': 'فاتح',
    'Dark': 'داكن',
    'Check for updates': 'التحقق من التحديثات',
    'Update available': 'يتوفّر تحديث',
    'App version': 'إصدار التطبيق',
    'Signing out…': 'جارٍ تسجيل الخروج…',
    'Log out': 'تسجيل الخروج',
    'ADMIN': 'مشرف',

    // ---- rules sheet ----
    '1 pt under 60 min · 2 pts from 60 min':
        'نقطة واحدة أقل من 60 دقيقة · نقطتان من 60 دقيقة',
    'Goals': 'الأهداف',
    'GK / DEF 6 · MID 5 · FWD 4': 'حارس/دفاع 6 · وسط 5 · هجوم 4',
    'Assists': 'التمريرات الحاسمة',
    '3 pts': '3 نقاط',
    'Clean sheet': 'الشباك النظيفة',
    'GK / DEF 4 · MID 1': 'حارس/دفاع 4 · وسط 1',
    'Cards': 'البطاقات',
    'Yellow -1 · Red -3': 'أصفر -1 · أحمر -3',
    'Captain': 'القائد',
    'Double points (x2)': 'نقاط مضاعفة (×2)',
    'Auto-sub': 'التبديل التلقائي',
    'A starter with 0 minutes is replaced by the first valid sub in order':
        'اللاعب الأساسي الذي يلعب 0 دقيقة يُستبدل بأول بديل صالح حسب الترتيب',
    'Deadline': 'الموعد النهائي',
    'Every gameweek locks at its deadline — transfers and lineup changes are disabled':
        'تُقفل كل جولة عند موعدها النهائي — تُعطّل الانتقالات وتغييرات التشكيلة',

    // ---- auth ----
    'Welcome back': 'مرحباً بعودتك',
    'Build your club': 'أنشئ ناديك',
    'Sign in to manage your squad.': 'سجّل الدخول لإدارة تشكيلتك.',
    'One account, one team, one shot at the title.':
        'حساب واحد، فريق واحد، وفرصة للقب.',
    'Sign in': 'تسجيل الدخول',
    'Register': 'حساب جديد',
    'Team name': 'اسم الفريق',
    'e.g. Faculty FC': 'مثال: فريق الكلية',
    'Use at least 3 characters.': 'استخدم 3 أحرف على الأقل.',
    'Email': 'البريد الإلكتروني',
    'you@university.edu': 'you@university.edu',
    'Enter a valid email.': 'أدخل بريداً إلكترونياً صالحاً.',
    'Password': 'كلمة المرور',
    'At least 6 characters.': '6 أحرف على الأقل.',
    'Forgot password?': 'نسيت كلمة المرور؟',
    'You will not need to sign in again on this device.':
        'لن تحتاج لتسجيل الدخول مجدداً على هذا الجهاز.',
    'You will sign in again next time the app opens.':
        'ستسجّل الدخول مجدداً عند فتح التطبيق في المرة القادمة.',
    'Create account': 'إنشاء الحساب',
    'New here?': 'جديد هنا؟',
    'Already registered?': 'مسجّل مسبقاً؟',
    'Your batch': 'دفعتك',
    'Select your batch': 'اختر دفعتك',
    'Please choose your batch.': 'يرجى اختيار دفعتك.',

    // ---- auth errors ----
    'Wrong email or password.': 'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
    'This email already has an account. Sign in instead.':
        'هذا البريد يملك حساباً بالفعل. سجّل الدخول بدلاً من ذلك.',
    'Please confirm your email, then sign in.':
        'يرجى تأكيد بريدك الإلكتروني ثم تسجيل الدخول.',
    'Too many attempts. Wait a minute and try again.':
        'محاولات كثيرة. انتظر دقيقة ثم أعد المحاولة.',
    'Password must be at least 6 characters.':
        'يجب أن تكون كلمة المرور 6 أحرف على الأقل.',
    'Enter your email first, then tap "Forgot password".':
        'أدخل بريدك الإلكتروني أولاً ثم اضغط "نسيت كلمة المرور".',
    'Could not send the reset email. Check your connection.':
        'تعذّر إرسال بريد إعادة التعيين. تحقّق من اتصالك.',
    'Something went wrong. Check your connection.':
        'حدث خطأ ما. تحقّق من اتصالك.',
    'Account created. Check your email to confirm, then sign in.':
        'تم إنشاء الحساب. تحقّق من بريدك للتأكيد ثم سجّل الدخول.',

    // ---- common ----
    'Cancel': 'إلغاء',
    'Confirm': 'تأكيد',
    'You are on the latest version.': 'لديك أحدث إصدار.',
    'My Club': 'ناديي',
  };
}

class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate();

  @override
  bool isSupported(Locale locale) =>
      const ['en', 'ar'].contains(locale.languageCode);

  @override
  Future<AppStrings> load(Locale locale) async => AppStrings(locale);

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppStrings> old) => false;
}

/// Convenience: the localizations delegates the app needs (our strings plus
/// the Material/Widgets/Cupertino built-ins, which also drive RTL).
const List<LocalizationsDelegate<dynamic>> kUniLocalizationsDelegates = [
  AppStrings.delegate,
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];
