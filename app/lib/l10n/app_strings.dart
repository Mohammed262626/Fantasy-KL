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

  // ---- More > Status (see 0048_uni_status.sql) ---------------------------

  /// `Gameweek <n> Status`
  String gwStatusTitle(int n) =>
      isArabic ? 'حالة الجولة $n' : 'Gameweek $n Status';

  /// `Gameweek <n> Summary`
  String gwSummaryTitle(int n) =>
      isArabic ? 'ملخّص الجولة $n' : 'Gameweek $n Summary';

  /// `Gameweek <n> Team of the Week`
  String gwTeamOfWeek(int n) =>
      isArabic ? 'أفضل فريق في الجولة $n' : 'Gameweek $n Team of the Week';

  /// "Top transfers in this gameweek" / out.
  String gwTransfersTitle(bool outgoing) => isArabic
      ? (outgoing
            ? 'أكثر الانتقالات خروجاً هذه الجولة'
            : 'أكثر الانتقالات دخولاً هذه الجولة')
      : (outgoing
            ? 'Top transfers out this gameweek'
            : 'Top transfers in this gameweek');

  /// "GW13 · 15pts" — the name plate under a top-player shirt.
  String gwTopPlayerPlate(int gw, int pts) =>
      isArabic ? 'ج$gw · $pts نقطة' : 'GW$gw · ${pts}pts';

  /// "£7.5m"
  String money(double v) => '£${v.toStringAsFixed(1)}m';

  /// "13 Dec" — a fixture day.
  String dayMonth(DateTime d) {
    const en = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    const ar = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    final m = (isArabic ? ar : en)[d.month - 1];
    return '${d.day} $m';
  }

  static const Map<String, String> _ar = {
    // ---- bottom nav ----
    'Home': 'الرئيسية',
    'Leagues': 'الدوريات',
    'Fixtures': 'المباريات',
    'Feed': 'الأخبار',
    'More': 'المزيد',

    // ---- admin section labels ----
    'Gameweeks': 'الجولات',
    'Teams & players': 'الفرق واللاعبون',
    'Reports': 'البلاغات',
    'Managers': 'المدراء',

    // ---- reports ----
    'Report': 'بلاغ',
    'reports': 'بلاغ',
    'No reports yet.': 'لا توجد بلاغات بعد.',
    'OPEN': 'مفتوح',
    'RESOLVED': 'تمّ الحل',
    'Mark resolved': 'وضع كمحلول',
    'Delete report?': 'حذف البلاغ؟',
    'Delete report': 'حذف البلاغ',
    'Report resolved.': 'تمّ وضع البلاغ كمحلول.',
    'Report reopened.': 'تمّت إعادة فتح البلاغ.',
    'Could not update the report.': 'تعذّر تحديث البلاغ.',
    'Report deleted.': 'تمّ حذف البلاغ.',
    'Could not delete the report.': 'تعذّر حذف البلاغ.',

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

    // ---- profile / team name ----
    'Change team name': 'تغيير اسم الفريق',
    'Team name updated.': 'تم تحديث اسم الفريق.',
    'Could not update the team name.': 'تعذّر تحديث اسم الفريق.',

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
    'Something went wrong. Please try again.':
        'حدث خطأ ما. يرجى المحاولة مرة أخرى.',
    'Account created. Check your email to confirm, then sign in.':
        'تم إنشاء الحساب. تحقّق من بريدك للتأكيد ثم سجّل الدخول.',

    // ---- common ----
    'Cancel': 'إلغاء',
    'Confirm': 'تأكيد',
    'Continue': 'متابعة',
    'Apply': 'تطبيق',
    'You are on the latest version.': 'لديك أحدث إصدار.',
    'My Club': 'ناديي',
    'Refresh': 'تحديث',
    'Retry': 'إعادة المحاولة',
    'Save': 'حفظ',
    'Close': 'إغلاق',
    'Yes': 'نعم',
    'No': 'لا',
    'Search': 'بحث',

    // ---- price change (0064) ----
    'Price change': 'تغيير الأسعار',
    'Price changes': 'تغيّرات الأسعار',
    'App updates': 'تحديثات التطبيق',
    'Raise every active player by a percentage.':
        'ارفع سعر كل لاعب نشط بنسبة مئوية.',
    'Prices are capped at 15.0m and every manager is notified.':
        'الأسعار محدودة بـ 15.0 مليون ويُبلَّغ كل مدير.',
    'Raise all prices by': 'ارفع كل الأسعار بنسبة',
    'Every active player rises by this percentage, capped at 15.0m. Managers are notified.':
        'يرتفع سعر كل لاعب نشط بهذه النسبة (بحد أقصى 15.0 مليون)، ويُبلَّغ كل مدير.',
    'Prices updated': 'حُدّثت الأسعار',
    'Could not update prices.': 'تعذّر تحديث الأسعار.',
    'Choose a percentage between 5 and 20.': 'اختر نسبة بين 5 و20.',

    // ---- home tabs ----
    'My Team': 'فريقي',
    'Points': 'النقاط',
    'Transfers': 'الانتقالات',
    'No gameweek yet': 'لا توجد جولة بعد',
    'Gameweek': 'الجولة',
    'locked': 'مقفلة',
    'Squad refreshed.': 'تم تحديث التشكيلة.',
    'No squad yet': 'لا يوجد فريق بعد',
    'No squad yet.': 'لا يوجد فريق بعد.',
    'Pick your squad to start scoring points.': 'اختر تشكيلتك لبدء جمع النقاط.',
    'Could not load your squad.': 'تعذّر تحميل تشكيلتك.',
    'Squad': 'التشكيلة',
    'Bench': 'البدلاء',
    'Star = best value': '★ = أفضل قيمة',
    'Easy': 'سهل',
    'Medium': 'متوسط',
    'Hard': 'صعب',
    'Star': 'الأفضل',
    'BEST VALUE': 'أفضل قيمة',

    // ---- lineup (My Team) ----
    'Invalid formation': 'تشكيلة غير صالحة',
    'Lineup saved.': 'تم حفظ التشكيلة.',
    'Could not save the lineup. Check your connection.':
        'تعذّر حفظ التشكيلة. تحقّق من اتصالك.',
    'Make captain': 'اجعله القائد',
    'Remove captain': 'إزالة القائد',
    'Make vice-captain': 'اجعله نائب القائد',
    'Remove vice-captain': 'إزالة نائب القائد',
    'Player info': 'معلومات اللاعب',
    'Only a starter can wear the armband.': 'لا يرتدي الشارة إلا لاعب أساسي.',
    'Locked — deadline passed': 'مقفلة — انتهى الموعد',
    'Unsaved changes': 'تغييرات غير محفوظة',
    'Reset unsaved changes': 'إلغاء التغييرات غير المحفوظة',
    'Save team': 'حفظ الفريق',
    'Locked': 'مقفلة',
    'Unsaved changes discarded.': 'تم إلغاء التغييرات غير المحفوظة.',
    'Deadline passed — swaps and captain changes are locked.':
        'انتهى الموعد — التبديلات وتغيير القائد مقفلة.',
    'Position': 'المركز',
    'Club': 'النادي',
    'Status': 'الحالة',
    'Available': 'متاح',
    'Unavailable': 'غير متاح',
    'Role': 'الدور',
    'Starting XI': 'التشكيلة الأساسية',
    'Substitute': 'بديل',
    'Points and prices live in the Points and Transfers tabs.':
        'تظهر النقاط والأسعار في تبويبي النقاط والانتقالات.',
    'The deadline has passed — your squad is locked.':
        'انتهى الموعد — تشكيلتك مقفلة.',
    'No squad found. Reload and try again.':
        'لم يُعثر على التشكيلة. أعد التحميل وحاول مجدداً.',
    'The captain must be in the starting XI.':
        'يجب أن يكون القائد ضمن التشكيلة الأساسية.',
    'The vice-captain must be in the starting XI.':
        'يجب أن يكون نائب القائد ضمن التشكيلة الأساسية.',
    'Captain and vice must be different players.':
        'يجب أن يكون القائد ونائبه لاعبين مختلفين.',
    'One of the players is no longer in your squad.':
        'أحد اللاعبين لم يعد في تشكيلتك.',
    'The same player appears twice in the lineup.':
        'اللاعب نفسه مكرر في التشكيلة.',
    'The starting XI must contain exactly 11 players.':
        'يجب أن تضم التشكيلة 11 لاعباً بالضبط.',
    'The bench must contain exactly 4 players.':
        'يجب أن يضم مقعد البدلاء 4 لاعبين بالضبط.',
    'A player cannot be both a starter and a substitute.':
        'لا يمكن أن يكون اللاعب أساسياً وبديلاً في الوقت نفسه.',
    'Could not update the squad': 'تعذّر تحديث التشكيلة',

    // ---- points (Home) ----
    'No gameweeks yet': 'لا توجد جولات بعد',
    'The season schedule appears here once it is published.':
        'يظهر جدول الموسم هنا بعد نشره.',
    'Finished': 'انتهت',
    'In progress': 'جارية',
    'Upcoming': 'قادمة',
    'Previous gameweek': 'الجولة السابقة',
    'Next gameweek': 'الجولة التالية',
    'Choose gameweek': 'اختر الجولة',
    'POINTS': 'النقاط',
    'CAPTAIN': 'القائد',
    'AVERAGE': 'المتوسط',
    'HIGHEST': 'الأعلى',
    'TRANSFERS': 'الانتقالات',
    'COST': 'التكلفة',
    'Minutes': 'الدقائق',
    'Yellow cards': 'بطاقات صفراء',
    'Red cards': 'بطاقات حمراء',
    'Total': 'الإجمالي',
    'Captain doubled': 'القائد مضاعف',
    'Bench points are not counted in the GW total.':
        'نقاط البدلاء لا تُحتسب في إجمالي الجولة.',
    'OUT': 'خارج',
    'UNAVAILABLE': 'غير متاح',

    // ---- transfers (Home) ----
    'Deadline passed — transfers are disabled until the next gameweek opens.':
        'انتهى الموعد — الانتقالات معطّلة حتى تُفتح الجولة التالية.',
    'That transfer is already staged — undo it below.':
        'هذا الانتقال مُدرج مسبقاً — تراجع عنه بالأسفل.',
    'Pending transfers': 'الانتقالات المعلّقة',
    'Remove': 'إزالة',
    'FREE': 'المجانية',
    'BANK': 'الرصيد',
    'DEADLINE': 'الموعد النهائي',
    'Deadline passed': 'انتهى الموعد',
    'Stage a transfer first': 'أدرج انتقالاً أولاً',
    'Confirm 1 transfer': 'تأكيد انتقال واحد',
    'transfers': 'انتقالات',
    'Pending deals exceed your bank.': 'الانتقالات المعلّقة تتجاوز رصيدك.',
    'The deadline has passed — these transfers were not saved.':
        'انتهى الموعد — لم تُحفظ هذه الانتقالات.',
    'Transfers confirmed.': 'تم تأكيد الانتقالات.',
    'Could not confirm the transfers. Check your connection.':
        'تعذّر تأكيد الانتقالات. تحقّق من اتصالك.',
    'Could not confirm the transfers': 'تعذّر تأكيد الانتقالات',
    'The deadline has passed.': 'انتهى الموعد.',
    'Deals exceed your bank.': 'الانتقالات تتجاوز رصيدك.',
    'Max 4 players from one club.': 'بحد أقصى 4 لاعبين من نادٍ واحد.',
    'Max 6 players from one club.': 'بحد أقصى 6 لاعبين من نادٍ واحد.',
    'Replacement must play the same position.':
        'يجب أن يلعب البديل في المركز نفسه.',
    'That player is already in your squad.': 'هذا اللاعب في تشكيلتك بالفعل.',
    'A player you are selling is no longer in your squad.':
        'أحد اللاعبين الذين تبيعهم لم يعد في تشكيلتك.',
    'A replacement is no longer available.': 'أحد البدلاء لم يعد متاحاً.',
    'The same player appears twice in the deal.': 'اللاعب نفسه مكرر في الصفقة.',
    'Sell one player for each replacement.': 'بِع لاعباً مقابل كل بديل.',

    // ---- replacement picker ----
    'Replace': 'استبدال',
    'Reset filters': 'إعادة ضبط الفلاتر',
    'The market is empty.': 'السوق فارغ.',
    'of': 'من',
    'players': 'لاعب',
    'Only': 'فقط',
    'can replace him': 'يمكنه استبداله',
    'No players match the filters.': 'لا يوجد لاعبون مطابقون للفلاتر.',
    'Search by name': 'ابحث بالاسم',
    'All': 'الكل',
    'All batches': 'كل الدفعات',
    'Batch': 'دفعة',
    'Sort': 'ترتيب',
    'Price': 'السعر',
    'Total points': 'إجمالي النقاط',
    'Clean sheets': 'شباك نظيفة',
    'Form': 'الحالة',
    'Selected %': 'نسبة الاختيار %',
    'In squad': 'في التشكيلة',
    'Wrong position': 'مركز خاطئ',
    'Over budget': 'يتجاوز الرصيد',
    'Max 4/batch': 'بحد أقصى 4/نادٍ',
    'Max 6/batch': 'بحد أقصى 6/نادٍ',

    // ---- squad selection ----
    'Squad is full — remove someone first.':
        'التشكيلة ممتلئة — أزل أحد اللاعبين أولاً.',
    'You already have': 'لديك بالفعل',
    'players from one club.': 'لاعبين من نادٍ واحد.',
    'Max': 'بحد أقصى',
    'That would take you over the 100.0m budget.':
        'هذا سيتجاوز ميزانية 100.0 مليون.',
    'Auto-pick filled': 'الاختيار التلقائي عبّأ',
    'finish the rest manually.': 'أكمل الباقي يدوياً.',
    'Confirm your squad': 'تأكيد تشكيلتك',
    'One time only — you cannot pick a new squad later.':
        'مرة واحدة فقط — لا يمكنك اختيار تشكيلة جديدة لاحقاً.',
    'Team': 'الفريق',
    'Players': 'اللاعبون',
    'Spent': 'المنفَق',
    'Bank': 'الرصيد',
    'Back': 'رجوع',
    'Could not save the squad. Check your connection.':
        'تعذّر حفظ التشكيلة. تحقّق من اتصالك.',
    'You already have a squad. Reload the app.':
        'لديك تشكيلة بالفعل. أعد تحميل التطبيق.',
    'Your session expired. Sign in again.': 'انتهت جلستك. سجّل الدخول مجدداً.',
    'Squad exceeds the 100.0m budget.': 'التشكيلة تتجاوز ميزانية 100.0 مليون.',
    'Pick exactly 15 players.': 'اختر 15 لاعباً بالضبط.',
    'The same player was picked twice.': 'تم اختيار اللاعب نفسه مرتين.',
    'A player is missing from the squad list.':
        'أحد اللاعبين ناقص من قائمة التشكيلة.',
    'A player cannot be a starter and a substitute.':
        'لا يمكن أن يكون اللاعب أساسياً وبديلاً.',
    'The starting XI must contain 11 players.':
        'يجب أن تضم التشكيلة 11 لاعباً.',
    'The bench must contain 4 players.': 'يجب أن يضم مقعد البدلاء 4 لاعبين.',
    'A player is no longer available.': 'أحد اللاعبين لم يعد متاحاً.',
    'Pick exactly 2 goalkeepers.': 'اختر حارسين بالضبط.',
    'Pick exactly 5 defenders.': 'اختر 5 مدافعين بالضبط.',
    'Pick exactly 5 midfielders.': 'اختر 5 لاعبي وسط بالضبط.',
    'Pick exactly 3 forwards.': 'اختر 3 مهاجمين بالضبط.',
    'Starters must line up 1-4-4-2.': 'يجب أن تصطف الأساسيون 1-4-4-2.',
    'Bench needs one GK, DEF, MID and FWD.':
        'يحتاج البدلاء إلى حارس ومدافع ووسط ومهاجم.',
    'Could not save the squad': 'تعذّر حفظ التشكيلة',
    'Could not load the player market.': 'تعذّر تحميل سوق اللاعبين.',
    'Squad Selection': 'اختيار التشكيلة',
    'One time only': 'مرة واحدة فقط',
    'Sign out': 'تسجيل الخروج',
    'left': 'متبقٍ',
    'Auto-pick': 'اختيار تلقائي',
    'Clear': 'مسح',
    'Player market': 'سوق اللاعبين',
    'shown': 'ظاهر',
    'ALL': 'الكل',
    'All clubs': 'كل الأندية',
    'PICKED': 'مختار',
    'ADD': 'إضافة',
    'Review & confirm': 'مراجعة وتأكيد',
    'Check positions': 'تحقّق من المراكز',
    'Pick': 'اختر',
    'more players': 'لاعبين آخرين',

    // ---- leagues ----
    'General & batch standings': 'الترتيب العام وترتيب الدفعة',
    'No results yet — standings appear after the first gameweek is scored.':
        'لا نتائج بعد — يظهر الترتيب بعد احتساب الجولة الأولى.',
    'Your batch is not set in your profile.':
        'لم تُحدَّد دفعتك في ملفك الشخصي.',
    'No results in': 'لا نتائج في',
    'yet.': 'بعد.',
    'General': 'العام',
    'My Batch': 'دفعتي',
    'Could not load the standings.': 'تعذّر تحميل الترتيب.',
    'TEAM': 'الفريق',
    'GW': 'الجولة',
    'TOTAL': 'الإجمالي',
    'League': 'دوري',
    'Private': 'خاص',
    'Public': 'عام',
    'code': 'الرمز',
    'You are not in this league.': 'أنت لست في هذا الدوري.',
    'No teams in this league yet.': 'لا فرق في هذا الدوري بعد.',
    'Rank': 'المرتبة',

    // ---- fixtures ----
    'Matches by gameweek': 'المباريات حسب الجولة',
    'No fixtures yet': 'لا مباريات بعد',
    'The admin has not published a gameweek schedule.':
        'لم ينشر المشرف جدول الجولة بعد.',
    'No matches for gameweek': 'لا مباريات في الجولة',
    'Results confirmed': 'النتائج مؤكدة',
    'Deadline open': 'الموعد مفتوح',

    // ---- feed ----
    'News from the league': 'أخبار الدوري',
    'All caught up': 'اطّلعت على كل شيء',
    'posts': 'منشور',
    'unread': 'غير مقروء',
    'Mark all as read': 'تعليم الكل كمقروء',
    'Feed settings': 'إعدادات الأخبار',
    'No posts yet': 'لا منشورات بعد',
    'League news and admin announcements will appear here.':
        'تظهر أخبار الدوري وإعلانات المشرف هنا.',
    'Pinned': 'مثبّت',
    'News': 'أخبار',
    'No unread posts.': 'لا منشورات غير مقروءة.',
    'Nothing in this filter.': 'لا شيء في هذا الفلتر.',
    'TODAY': 'اليوم',
    'YESTERDAY': 'أمس',
    'EARLIER': 'أقدم',
    'Unread only': 'غير المقروء فقط',
    'Post': 'منشور',
    'Open': 'فتح',
    'Mark as read': 'تعليم كمقروء',
    'Mark as unread': 'تعليم كغير مقروء',
    'Push notifications': 'الإشعارات الفورية',
    'Delivered by the league server for new posts.':
        'يُسلّمها خادم الدوري عند وجود منشورات جديدة.',
    'Quiet hours': 'ساعات الهدوء',
    'Silence alerts between 22:00 and 08:00.':
        'إسكات التنبيهات بين 22:00 و08:00.',
    'Notifications': 'الإشعارات',
    'Notification settings': 'إعدادات الإشعارات',
    'Mark all read': 'تعليم الكل كمقروء',
    'No notifications yet': 'لا توجد إشعارات بعد',
    'News, messages and results': 'أخبار ورسائل ونتائج',
    'News, results and match events will appear here.':
        'ستظهر هنا الأخبار والنتائج وأحداث المباريات.',
    'Messages': 'رسائل',
    'Results': 'النتائج',
    'Report a problem': 'الإبلاغ عن مشكلة',
    'Tell the admins what went wrong.': 'أخبر الإدارة بما حدث.',
    'Your report is saved and opens a WhatsApp chat with the league admins.':
        'يُحفظ تقريرك ويفتح محادثة واتساب مع إدارة الدوري.',
    'Subject': 'الموضوع',
    'Optional': 'اختياري',
    'Required': 'إلزامي',
    'e.g. The score is wrong': 'مثال: النتيجة غير صحيحة',
    'Message': 'الرسالة',
    'Describe the problem…': 'اشرح المشكلة…',
    'Attached': 'مُرفق',
    'Send report': 'إرسال التقرير',
    'Sending…': 'جارٍ الإرسال…',
    'Report saved. WhatsApp is opening so you can send it to the admins.':
        'تم حفظ التقرير. يفتح واتساب لإرساله إلى الإدارة.',
    'Please describe the problem in a few words.': 'صِف المشكلة ببضع كلمات.',
    'You have reached the limit of 3 reports an hour.':
        'بلغت حدّ 3 تقارير في الساعة.',
    'Please wait a moment before sending another report.':
        'انتظر لحظة قبل إرسال تقرير آخر.',
    'The message is too long.': 'الرسالة طويلة جدًا.',
    'Please sign in again.': 'يُرجى تسجيل الدخول من جديد.',
    'Could not send the report. Check your connection.':
        'تعذّر إرسال التقرير. تحقّق من اتصالك.',
    'PINNED': 'مثبّت',

    // ---- forgot password / admin-issued temporary password ----
    'Forgot your password?': 'نسيت كلمة المرور؟',
    'Message the league admins on WhatsApp and they will give you a one-time temporary password. You will set your own when you sign in.':
        'راسل إدارة الدوري على واتساب وسيمنحونك كلمة مرور مؤقتة تُستعمل مرة واحدة. ستضع كلمتك الخاصة عند تسجيل الدخول.',
    'Message on WhatsApp': 'راسلنا على واتساب',
    'Hello, I forgot my password and need a temporary one.':
        'مرحباً، نسيت كلمة المرور وأحتاج كلمة مؤقتة.',
    'Check your email': 'تفقّد بريدك الإلكتروني',
    'Open the link and set a new password. The link expires in one hour — check your spam folder if you do not see it.':
        'افتح الرابط وضع كلمة مرور جديدة. ينتهي الرابط خلال ساعة — تحقّق من مجلد البريد المزعج إن لم تجده.',
    'Set a new password for your account to continue.':
        'ضع كلمة مرور جديدة لحسابك للمتابعة.',
    'Hello, I forgot my password and need help signing in.':
        'مرحباً، نسيت كلمة المرور وأحتاج مساعدة في تسجيل الدخول.',
    'OK': 'حسناً',
    'Could not open WhatsApp. Contact the admins on 00249967827496.':
        'تعذّر فتح واتساب. راسل الإدارة على 00249967827496.',
    'Choose a new password': 'اختر كلمة مرور جديدة',
    'The admins gave you a temporary password. Set your own to continue.':
        'منحتك الإدارة كلمة مرور مؤقتة. ضع كلمتك الخاصة للمتابعة.',
    'New password': 'كلمة المرور الجديدة',
    'Confirm new password': 'تأكيد كلمة المرور الجديدة',
    'The passwords do not match.': 'كلمتا المرور غير متطابقتين.',
    'Save password': 'حفظ كلمة المرور',
    'Password changed. Welcome back.': 'تم تغيير كلمة المرور. أهلاً بعودتك.',
    'Could not change the password. Check your connection.':
        'تعذّر تغيير كلمة المرور. تحقّق من اتصالك.',
    'managers': 'مدراء',
    'No managers yet.': 'لا يوجد مدراء بعد.',
    'No managers match your search.': 'لا يوجد مدراء يطابقون البحث.',
    'Search by email or team name…': 'ابحث بالبريد الإلكتروني أو اسم الفريق…',
    'TEMP PASSWORD': 'كلمة مؤقتة',
    'manager': 'مدير',
    'Issue temporary password': 'إصدار كلمة مرور مؤقتة',
    'Issue a temporary password?': 'إصدار كلمة مرور مؤقتة؟',
    'The manager will be asked to change it when they sign in.':
        'سيُطلب من المدير تغييرها عند تسجيل الدخول.',
    'Issue password': 'إصدار كلمة المرور',
    'Temporary password': 'كلمة المرور المؤقتة',
    'For': 'لـ',
    'Send this to the manager now. It works once and they must change it when they sign in.':
        'أرسلها للمدير الآن. تعمل مرة واحدة وعليه تغييرها عند تسجيل الدخول.',
    'Done': 'تم',
    'Copy': 'نسخ',
    'Password copied.': 'تم نسخ كلمة المرور.',
    'Admin accounts cannot be reset this way.':
        'حسابات الأدمن لا يمكن إعادة تعيينها بهذه الطريقة.',
    'That manager no longer exists.': 'هذا المدير لم يعد موجوداً.',
    'Could not reset the password. Check your connection.':
        'تعذّر إعادة تعيين كلمة المرور. تحقّق من اتصالك.',

    // ---- splash / update ----
    'Checking your session…': 'جارٍ التحقق من جلستك…',
    'Update': 'تحديث',
    'available': 'متاح',
    'Tap to download and install': 'اضغط للتنزيل والتثبيت',
    'Later': 'لاحقاً',
    'App update': 'تحديث التطبيق',
    'Checking…': 'جارٍ التحقق…',
    'Installed': 'المثبّت',
    'You are up to date': 'لديك أحدث إصدار',
    'There is no newer release on GitHub right now.':
        'لا يوجد إصدار أحدث على GitHub الآن.',
    'Check again': 'تحقق مجدداً',
    'Version': 'الإصدار',
    'Download the new APK directly. Android will ask you to '
            'allow installs from this app the first time.':
        'نزّل ملف APK الجديد مباشرة. سيسألك أندرويد مرة واحدة عن السماح '
        'بالتثبيت من هذا التطبيق.',
    'What is new': 'الجديد',
    "What's new": 'ما الجديد',
    'Got it': 'تمام',
    'No release notes were provided.': 'لم تُقدَّم ملاحظات إصدار.',
    'Open the releases page': 'افتح صفحة الإصدارات',
    'This release has no APK attached — open the releases page instead.':
        'لا يوجد ملف APK مرفق بهذا الإصدار — افتح صفحة الإصدارات بدلاً من ذلك.',
    'Download': 'تنزيل',
    'Verifying file…': 'جارٍ التحقق من الملف…',
    'Downloading…': 'جارٍ التنزيل…',
    'Downloaded and verified': 'تم التنزيل والتحقق',
    'Install update': 'تثبيت التحديث',
    'Allow "Install unknown apps" for this app, then try again.':
        'اسمح بـ"تثبيت التطبيقات غير المعروفة" لهذا التطبيق ثم حاول مجدداً.',
    'Could not open the installer. Try the releases page.':
        'تعذّر فتح المثبّت. جرّب صفحة الإصدارات.',

    // ---- admin panel ----
    'Manage players, gameweeks and scoring':
        'إدارة اللاعبين والجولات والاحتساب',
    'Could not verify admin access.': 'تعذّر التحقق من صلاحية المشرف.',
    'This area is for league admins only.': 'هذه المنطقة لمشرفي الدوري فقط.',
    'GWs': 'الجولات',
    'Stats': 'الإحصاءات',
    'Admins only': 'للمشرفين فقط',
    'gameweeks': 'جولة',
    'New GW': 'جولة جديدة',
    'CURRENT': 'الحالية',
    'FINISHED': 'منتهية',
    'UPCOMING': 'قادمة',
    'LOCKED': 'مقفلة',
    'Gameweek actions': 'إجراءات الجولة',
    'Edit': 'تعديل',
    'Set current': 'تعيين كحالية',
    'Reopen': 'إعادة فتح',
    'Mark finished': 'تعليم كمنتهية',
    'Unlock transfers': 'فتح الانتقالات',
    'Lock transfers': 'قفل الانتقالات',
    'Delete': 'حذف',
    'Gameweek created.': 'تم إنشاء الجولة.',
    'Gameweek updated.': 'تم تحديث الجولة.',
    'That gameweek number already exists.': 'رقم الجولة هذا موجود بالفعل.',
    'Could not save the gameweek.': 'تعذّر حفظ الجولة.',
    'is now current.': 'أصبحت الحالية الآن.',
    'Could not open that gameweek.': 'تعذّر فتح تلك الجولة.',
    'Gameweek marked finished.': 'تم تعليم الجولة كمنتهية.',
    'Gameweek reopened.': 'أُعيد فتح الجولة.',
    'Could not update the gameweek.': 'تعذّر تحديث الجولة.',
    'Transfers locked.': 'تم قفل الانتقالات.',
    'Transfers unlocked.': 'تم فتح الانتقالات.',
    'Could not update the lock.': 'تعذّر تحديث القفل.',
    'Delete Gameweek': 'حذف الجولة',
    'This gameweek has': 'تحتوي هذه الجولة على',
    'fixture(s) and': 'مباراة و',
    'stat line(s). Deleting removes all of that data too.':
        'سطر إحصائي. الحذف يزيل كل هذه البيانات أيضاً.',
    'This gameweek has no fixtures or stats yet.':
        'لا مباريات أو إحصاءات في هذه الجولة بعد.',
    'Delete with all data': 'حذف مع كل البيانات',
    'Gameweek deleted.': 'تم حذف الجولة.',
    'Could not delete the gameweek.': 'تعذّر حذف الجولة.',
    'Edit gameweek': 'تعديل الجولة',
    'Create gameweek': 'إنشاء جولة',
    'Change the number or the deadline.': 'غيّر الرقم أو الموعد النهائي.',
    'A new gameweek opens for the squad market.':
        'تفتح جولة جديدة لسوق التشكيلات.',
    'Number': 'الرقم',
    'All times are local; stored as UTC.':
        'كل الأوقات محلية؛ وتُخزَّن بتوقيت UTC.',
    'This deadline is in the past — the gameweek will start locked.':
        'هذا الموعد في الماضي — ستبدأ الجولة مقفلة.',
    'Enter a whole number of 1 or more.': 'أدخل عدداً صحيحاً يساوي 1 أو أكثر.',
    'Create': 'إنشاء',

    // admin feed
    'New post': 'منشور جديد',
    'Untitled': 'بدون عنوان',
    'Unpin post': 'إلغاء تثبيت المنشور',
    'Pin post': 'تثبيت المنشور',
    'Edit post': 'تعديل المنشور',
    'Delete post': 'حذف المنشور',
    'Post published.': 'تم نشر المنشور.',
    'Post updated.': 'تم تحديث المنشور.',
    'Could not save the post.': 'تعذّر حفظ المنشور.',
    'Post unpinned.': 'تم إلغاء تثبيت المنشور.',
    'Post pinned.': 'تم تثبيت المنشور.',
    'Could not update the post.': 'تعذّر تحديث المنشور.',
    'Delete post?': 'حذف المنشور؟',
    'Post deleted.': 'تم حذف المنشور.',
    'Could not delete the post.': 'تعذّر حذف المنشور.',
    'Update what the league sees.': 'حدّث ما يراه الدوري.',
    'Publishing notifies every device.': 'النشر يُشعر كل الأجهزة.',
    'Title (optional)': 'العنوان (اختياري)',
    'Body': 'المحتوى',
    'Image URL (optional)': 'رابط الصورة (اختياري)',
    'Pin to the top': 'تثبيت في الأعلى',
    'Publish': 'نشر',
    'No posts yet.': 'لا منشورات بعد.',

    // admin stats
    'Create a gameweek first.': 'أنشئ جولة أولاً.',
    'All matches': 'كل المباريات',
    'Search players…': 'ابحث عن اللاعبين…',
    'entered': 'مُدخَل',
    'All positions': 'كل المراكز',
    'With stats': 'بإحصاءات',
    'Without stats': 'بدون إحصاءات',
    'Recalculate': 'إعادة الاحتساب',
    'Calculate': 'احتساب',
    'points': 'نقطة',
    'no stats': 'لا إحصاءات',
    'stats saved.': 'تم حفظ الإحصاءات.',
    'Could not save those stats.': 'تعذّر حفظ تلك الإحصاءات.',
    'Make sure every fixture is marked Played and every player has a '
            'stat line — missing rows are scored as 0 minutes.':
        'تأكد من تعليم كل مباراة كمُلعِبة ومن وجود سطر إحصائي لكل لاعب — '
        'الأسطر الناقصة تُحتسب بصفر دقيقة.',
    'Results already exist. Recalculation overwrites them with the latest '
            'stats; the calendar and free transfers are untouched.':
        'النتائج موجودة بالفعل. إعادة الاحتساب تستبدلها بأحدث الإحصاءات؛ '
        'دون المساس بالتقويم أو الانتقالات المجانية.',
    'This scores every stat line, applies captain x2 and auto-subs, stores '
            'squad results, then opens the next gameweek.':
        'هذا يحتسب كل سطر إحصائي، ويطبق مضاعفة القائد والتبديلات التلقائية، '
        'ويخزّن نتائج التشكيلات، ثم يفتح الجولة التالية.',
    'calculated — results stored for': 'تم احتسابها — خُزّنت النتائج لـ',
    'squad(s).': 'تشكيلة.',
    'Admins only.': 'للمشرفين فقط.',
    'That gameweek no longer exists.': 'تلك الجولة لم تعد موجودة.',
    'Could not calculate the gameweek.': 'تعذّر احتساب الجولة.',
    'Use whole numbers only (0 or more).':
        'استخدم أعداداً صحيحة فقط (0 أو أكثر).',
    'Minutes cannot exceed 120.': 'الدقائق لا تتجاوز 120.',
    'Goals and assists cannot exceed 10 each.':
        'الأهداف والتمريرات الحاسمة لا تتجاوز 10 لكل منها.',
    'A player can get at most 2 yellows or 1 red.':
        'اللاعب يمكن أن ينال بطاقتين صفراوين أو حمراء واحدة كحد أقصى.',
    'A player with 0 minutes cannot score, assist or keep a clean sheet.':
        'اللاعب بصفر دقيقة لا يمكنه التسجيل أو التمرير أو الحفاظ على '
        'نظافة الشباك.',
    'A clean sheet needs at least 60 minutes.':
        'نظافة الشباك تتطلب 60 دقيقة على الأقل.',
    'Yellow': 'أصفر',
    'Red': 'أحمر',
    'Points are calculated by the gameweek button, not here.':
        'تُحتسب النقاط بزر الجولة، وليس هنا.',

    // admin players
    'Add': 'إضافة',
    'OFF': 'موقوف',
    'Edit player': 'تعديل اللاعب',
    'Delete player': 'حذف اللاعب',
    'Player added.': 'تمت إضافة اللاعب.',
    'Player updated.': 'تم تحديث اللاعب.',
    'Price must be between 2.0 and 15.0.': 'يجب أن يكون السعر بين 2.0 و15.0.',
    'Could not save the player.': 'تعذّر حفظ اللاعب.',
    'This removes the player from the market permanently.':
        'يزيل هذا اللاعب من السوق نهائياً.',
    'Player deleted.': 'تم حذف اللاعب.',
    'That player is in a squad; remove them there first.':
        'هذا اللاعب في تشكيلة؛ أزله من هناك أولاً.',
    'Could not delete the player.': 'تعذّر حذف اللاعب.',
    'Name is too short.': 'الاسم قصير جداً.',
    'That name already exists in this batch and position.':
        'هذا الاسم موجود بالفعل في هذه الدفعة والمركز.',
    'Could not check for duplicates. Try again.':
        'تعذّر التحقق من التكرار. حاول مجدداً.',
    'Add player': 'إضافة لاعب',
    'Add a player to the market.': 'أضف لاعباً إلى السوق.',
    'Update this player.': 'حدّث هذا اللاعب.',
    'Name': 'الاسم',
    'Price (£m)': 'السعر (£م)',
    'e.g. 7.5': 'مثال: 7.5',
    'Selectable': 'قابل للاختيار',

    // admin fixtures
    'Add fixture': 'إضافة مباراة',
    'No fixtures for this filter.': 'لا مباريات في هذا الفلتر.',
    'Enter final score': 'إدخال النتيجة النهائية',
    'Edit fixture': 'تعديل المباراة',
    'Delete fixture': 'حذف المباراة',
    'Home team': 'الفريق المضيف',
    'Away team': 'الفريق الضيف',
    'Enter the final score.': 'أدخل النتيجة النهائية.',
    'Save score': 'حفظ النتيجة',
    'Final score saved.': 'تم حفظ النتيجة النهائية.',
    'Could not save the score.': 'تعذّر حفظ النتيجة.',
    'Delete fixture?': 'حذف المباراة؟',
    'will be removed.': 'سيُزال.',
    'Fixture added.': 'تمت إضافة المباراة.',
    'Fixture updated.': 'تم تحديث المباراة.',
    'Could not save the fixture.': 'تعذّر حفظ المباراة.',
    'Fixture deleted.': 'تم حذف المباراة.',
    'Could not delete the fixture.': 'تعذّر حذف المباراة.',
    'Update the details or the result.': 'حدّث التفاصيل أو النتيجة.',
    'Schedule a match in a gameweek.': 'جدوِل مباراة في جولة.',
    'Home batch': 'الدفعة المضيفة',
    'Away batch': 'الدفعة الضيفة',
    'Venue': 'الملعب',
    'Scheduled': 'مجدولة',
    'Played': 'مُلعِبة',
    'Postponed': 'مؤجلة',
    'Cancelled': 'ملغاة',
    'Home goals': 'أهداف المضيف',
    'Away goals': 'أهداف الضيف',
    'Home and away must differ.': 'يجب أن يختلف المضيف عن الضيف.',
    'Kickoff must be after the GW': 'يجب أن يكون الانطلاق بعد الجولة',
    'deadline.': 'الموعد النهائي.',
    'Enter both scores as whole numbers between 0 and 99.':
        'أدخل النتيجتين كأعداد صحيحة بين 0 و99.',
    'SCHEDULED': 'مجدولة',
    'PLAYED': 'مُلعِبة',
    'POSTPONED': 'مؤجلة',
    'CANCELLED': 'ملغاة',

    // misc student-facing
    'Build step': 'خطوة البناء',
    'Points will appear after the matches.': 'ستظهر النقاط بعد المباريات.',

    // ---- rival team history ----
    'Live': 'مباشر',
    'Final': 'نهائي',
    'Open window': 'نافذة مفتوحة',
    'Could not load this team.': 'تعذّر تحميل هذا الفريق.',
    'No lineup recorded for this gameweek.':
        'لا توجد تشكيلة مسجّلة لهذه الجولة.',
    'No lineups recorded yet': 'لا توجد تشكيلات مسجّلة بعد',
    "A team's lineups appear here after its first deadline.":
        'تظهر تشكيلات الفريق هنا بعد أول موعد نهائي.',
    'Points update live while the gameweek is being played.':
        'تُحدّث النقاط مباشرةً أثناء لعب الجولة.',

    // ---- More > Status ----
    'Points / Rankings': 'النقاط / الترتيب',
    'Transfers / Finance': 'الانتقالات / المالية',
    'Gameweek points': 'نقاط الجولة',
    'Overall points': 'مجموع النقاط',
    'Gameweek rank': 'ترتيب الجولة',
    'Overall rank': 'الترتيب العام',
    'Total players': 'عدد المدراء',
    'Team ID': 'رقم الفريق',
    'Transfers this gameweek': 'انتقالات هذه الجولة',
    'Total transfers': 'إجمالي الانتقالات',
    'Free transfers': 'انتقالات مجانية',
    'Squad value': 'قيمة التشكيلة',
    'In the bank': 'الرصيد',
    'Total value': 'القيمة الإجمالية',
    'Provisional': 'مبدئية',
    'Highest score': 'أعلى نتيجة',
    'Average score': 'متوسط النتيجة',
    'Most selected': 'الأكثر اختياراً',
    'Most captained': 'الأكثر قيادة',
    'Most vice-captained': 'أكثر نائب قائد',
    'Transfers made': 'الانتقالات المنفّذة',
    'Team of the Week': 'أفضل فريق في الجولة',
    'Top players by gameweek': 'أفضل اللاعبين حسب الجولة',
    'Most valuable teams': 'أغلى الفرق',
    'Best leagues': 'أفضل الدوريات',
    'Injury news': 'أخبار الإصابات',
    'Load more': 'المزيد',
    'Newly added players': 'لاعبون مضافون حديثاً',
    'Doubtful': 'مشكوك',
    'Injured': 'مصاب',
    'Suspended': 'موقوف',
    'Back for GW': 'يعود في الجولة',
    'Nothing here yet.': 'لا يوجد شيء بعد.',
    'Could not load this card.': 'تعذّر تحميل هذه البطاقة.',
    'Match day': 'يوم المباريات',
    'Day': 'اليوم',
    'Matches': 'المباريات',
    'No players added yet.': 'لم يُضف لاعبون بعد.',
    'Player': 'اللاعب',
    'Average': 'المتوسط',
    'Members': 'الأعضاء',
    'Value': 'القيمة',
    'Injury status': 'حالة الإصابة',
    'Reason (optional)': 'السبب (اختياري)',
    'Return gameweek (optional)': 'جولة العودة (اختياري)',
    'e.g. Hamstring injury': 'مثال: إصابة في العضلة الخلفية',
    'e.g. 5': 'مثال: 5',
    'Suspend this player for the next gameweek?':
        'إيقاف هذا اللاعب للجولة القادمة؟',
    'Set suspended': 'تعيينه موقوفاً',
    'News (optional)': 'الخبر (اختياري)',
    'e.g. Hamstring — 75% chance of playing':
        'مثال: إصابة في العضلة الخلفية — فرصة اللعب 75%',
    'Match Details': 'تفاصيل المباراة',
    'Predict the winner': 'توقع الفائز',
    'For fun only — no points.': 'للمتعة فقط — بدون نقاط.',
    'Predictions are closed.': 'أُغلق التوقع.',
    'Prediction saved.': 'تم حفظ توقعك.',
    'Could not save your prediction. Check your connection.':
        'تعذّر حفظ توقعك. تحقّق من اتصالك.',
    'Draw': 'تعادل',
    'Away': 'الخارج',
    'Facts': 'الوقائع',
    'Line-ups': 'التشكيلات',
    'Events': 'الأحداث',
    'Full Time': 'نهاية المباراة',
    'HT': 'الشوط الأول',
    'Kick-off': 'ضربة البداية',
    'Goal': 'هدف',
    'Own goal': 'هدف عكسي',
    'Assist': 'التمريرة الحاسمة',
    'Yellow card': 'بطاقة صفراء',
    'Second yellow': 'بطاقة صفراء ثانية',
    'Red card': 'بطاقة حمراء',
    'Substitution': 'تبديل',
    'Penalty missed': 'ركلة جزاء مهدرة',
    'Penalty saved': 'ركلة جزاء تصدّى لها الحارس',
    'Goalkeeper save': 'تصدٍّ للحارس',
    'Man of the match': 'رجل المباراة',
    'Substitutes': 'البدلاء',
    'No events yet.': 'لا أحداث بعد.',
    'Match date': 'تاريخ المباراة',
    'Stadium': 'الملعب',
    'Referee': 'الحكم',
    'No line-ups published yet.': 'لم تُنشر التشكيلات بعد.',
    'No stats recorded yet.': 'لم تُسجَّل إحصاءات بعد.',
    'Team comparison': 'مقارنة الفريقين',
    'Match stats': 'إحصاءات المباراة',
    'Match editor': 'محرّر المباراة',
    'Setup': 'التهيئة',
    'Start match': 'بداية المباراة',
    'End first half': 'نهاية الشوط الأول',
    'Start second half': 'بداية الشوط الثاني',
    'End match': 'نهاية المباراة',
    'Add event': 'إضافة حدث',
    'Edit event': 'تعديل الحدث',
    'Delete event': 'حذف الحدث',
    'Undo': 'تراجع',
    'Publish result': 'نشر النتيجة',
    'Reopen match': 'إعادة فتح المباراة',
    'Published': 'منشور',
    'Not started': 'لم تبدأ',
    'Clock': 'الساعة',
    'Minute': 'الدقيقة',
    'Type': 'النوع',
    'Assist (optional)': 'التمريرة الحاسمة (اختياري)',
    'Player off': 'اللاعب الخارج',
    'Player on': 'اللاعب الداخل',
    'Formation': 'الخطة',
    'Starters': 'الأساسيون',
    'Save setup': 'حفظ التهيئة',
    'Add the line-ups first.': 'أضف التشكيلات أولًا.',
    'This match is published. Reopen it to make changes.':
        'المباراة منشورة. أعد فتحها للتعديل.',
    'Lock the result and mark the match as played? You can reopen it later.':
        'هل تريد قفل النتيجة وتحويل المباراة إلى منتهية؟ يمكنك إعادة فتحها لاحقًا.',
    'Reopening lets you change the result again.':
        'إعادة الفتح تتيح لك تعديل النتيجة مجددًا.',
    'Remove the most recently added event?': 'هل تريد حذف آخر حدث أُضيف؟',
    'Event added.': 'تمت إضافة الحدث.',
    'Event updated.': 'تم تحديث الحدث.',
    'Event deleted.': 'تم حذف الحدث.',
    'Undone.': 'تم التراجع.',
    'Result published.': 'تم نشر النتيجة.',
    'Match reopened.': 'تم إعادة فتح المباراة.',
    'Setup saved.': 'تم حفظ التهيئة.',
    'Could not save the event.': 'تعذّر حفظ الحدث.',
    'Could not save the setup.': 'تعذّر حفظ التهيئة.',
    'Could not publish the result.': 'تعذّر نشر النتيجة.',
    'Could not reopen the match.': 'تعذّر إعادة فتح المباراة.',
    'This player is not on the pitch.': 'هذا اللاعب ليس على الملعب.',
    'That player is not in the line-up.': 'هذا اللاعب ليس في التشكيلة.',
    'A second yellow needs a first booking.':
        'البطاقة الصفراء الثانية تحتاج إلى إنذار أول.',
    'The event is before kick-off.': 'الحدث قبل ضربة البداية.',
    'Pick a player first.': 'اختر لاعبًا أولًا.',
    'Pick the player coming on.': 'اختر اللاعب الداخل.',
    'Only goals take an assist.': 'التمريرة الحاسمة للأهداف فقط.',
    'The two XIs need one goalkeeper.': 'يجب أن تضم التشكيلة حارسًا واحدًا.',
    'Pick 11 starters.': 'اختر 11 أساسيًا.',
    'Bench players must be different.': 'يجب أن يختلف لاعبو البدلاء.',
    'Start the match first.': 'ابدأ المباراة أولًا.',
    'That player is already on the pitch.': 'هذا اللاعب على الملعب بالفعل.',
    'A player cannot assist their own goal.':
        'لا يمكن للاعب أن يمرّر هدفه بنفسه.',
    'Could not save the change.': 'تعذّر حفظ التغيير.',
    'Could not load this match.': 'تعذّر تحميل هذه المباراة.',
    'Saves': 'التصديات',
    'Bonus': 'نقاط إضافية',
    'Defensive contributions': 'المساهمات الدفاعية',
    'Own goals': 'الأهداف العكسية',
    'Penalties': 'الركلات الجزائية',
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
