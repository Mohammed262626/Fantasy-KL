# PROGRESS.md — KaMSA Fantasy KL

## الهدف الحالي

إعداد بيئة OpenCode للمشروع: توكنز أقل، ذاكرة عمل في ملفات، وانضباط ضد الانحراف.

## ما تم

- **إعادة تصميم الرئيسية بهوية «ورق كسلا»** (`app/lib/core/paper_theme.dart` جديد):
  - لوحة 4 ألوان ترابية (ورق `#F3EBDB`، أخضر `#1D4630`، برتقالي محروق `#BF5520`،
    أسود دافئ `#1F1710`)، حدود 2px، ظل صلب بلا blur، استدارة 3–6px، ملمس ورق.
  - خطوط: Tajawal (عناوين/نص) + BebasNeue (أرقام العدّاد/الإحصاءات)؛ نُزّلت TTFs
    إلى `assets/fonts` وسُجلت في `pubspec.yaml`.
  - أيقونات مرسومة بـ CustomPainter (13 أيقونة، سُمك خط موحّد) بدل Material/Lucide.
  - ألوان الدفعات B29–B35 داخل نفس العائلة الترابية + `batchColor/batchLabel`.
  - تحية حسب الوقت (`kamsaGreeting`) ولهجة طلابية في كل النصوص.
- `home_screen.dart` أعيد بناؤه بالكامل: عدّاد كبير ينزف خارج الحافة (OverflowBox)
  بأرقام Bebas 62px وقلب رقمي (rotateX) عند تغيّر الدقيقة، طابع «التشكيلة مكتملة»
  متداخل مع الحافة، شريط إحصاءات واحد بفواصل متقطعة، إشعارات كقصاصات ورقية،
  ومباريات كتذاكر مثقّبة برقاقة دفعة ملوّنة لكل فريق. نفس providers/المنطق/المسارات.
- شريط التنقل السفلي (`router.dart`) أصبح ورقياً بأيقونات مرسومة وخُطّ تحت التبويب النشط.
- **Push حقيقي عبر FCM** (تم البناء، وينتظر مفاتيح Firebase):
  - migration `0012_push_tokens.sql`: جدول `app.device_tokens` + RLS + RPCs
    `register_device_token` / `unregister_device_token` / `unregister_my_devices`.
  - edge function `push-send` (FCM v1 + JWT RS256 عبر jose): أنواع results / deadline /
    broadcast، تقليم التوكنات الميتة، ومنع التكرار.
  - `publish-gameweek` يستدعي push-send بعد النشر (best-effort، لا يفشل النشر).
  - التطبيق: `core/push.dart` (تهيئة Firebase من `.env`، تسجيل التوكن، إعادة التسجيل
    عند تدوير التوكن، إلغاء التسجيل عند الخروج) + `core/push_banner.dart` (بانر ورقي
    للتطبيق المفتوح + فتح المسار عند الضغط).
  - `notification_sync.dart` يُسجّل التوكن عند الدخول ويوقف الإشعارات المحلية المكررة
    (النتائج/الموعد) عندما يكون التوكن مسجّلاً فعلاً.
- فحوص: `flutter analyze` نظيف، 75 اختبار Flutter ناجح، 21 اختبار Deno ناجح
  (8 جديدة لـ push)، `deno check` نظيف للملفين.
- **بناء APK نجح**: `app-arm64-v8a-release.apk` 27.3MB (mod fast، 360s) — حزم
  Firebase تُبنى بدون google-services.json.
- **الـ migration مطبّقة**: `0012_push_tokens.sql` على قاعدة الإنتاج المحلية (54322)
  — الجدول + الفهارس + RLS + RPCs موجودة، و`push-send` يرد (401 missing_token)
  بدون إعادة تشغيل خدمة الدوال.
- اختبارات pgTAP: أُضيف `push_tokens_test.sql` (24 اختباراً: RLS، التكرار، تنظيف
  الخروج، رفض anon) والمجموع **149 اختباراً ناجحاً**.
- **إصدار v1.3.0**: versionCode 8، بناء full (22.5MB، 417s)، commit `5afff26`
  مدفوع، وrelease على GitHub مع الـ APK.
- تطبيق الإصدار `1.3.0+8` في `pubspec.yaml`.

## القرارات

- **FCM بدون google-services.json**: التهيئة بقيم من `.env` (FCM_PROJECT_ID/APP_ID/
  API_KEY/SENDER_ID) بدل إضافة Gradle plugin — يسمح بالبناء والتشغيل الآن، وpush
  يتوقف بهدوء لو المفاتيح غير موجودة (الإشعارات المحلية تبقى تعمل).
- **استخدام getToken() المهجور في firebase_messaging 17**: لأن `register()/onRegistered`
  الجديدة تُرجع Firebase Installation ID وليس FCM registration token المطلوب في FCM v1.
- **الإشعارات المحلية تبقى شبكة أمان**: لا تُعطَّل إلا عند وجود توكن مسجّل فعلياً.
- **`0012` طُبّقت على الإنتاج المحلي** (54322) و`push-send` يعمل بدون إعادة تشغيل
  الخدمة. المتبقي فقط الأسرار ومفاتيح FCM.

## المهمة التالية

- إضافة `FCM_SERVICE_ACCOUNT` و`PUSH_SHARED_SECRET` في `supabase/.env` وملء
  `FCM_*` في `app/.env` ثم إعادة بناء APK (v1.3.1) إذا احتجنا ربط الدفع فعلياً.
- مؤقّت systemd لتذكيرات 24h/1h (يستدعي push-send نوع deadline)، أو تركها محلية.
- تعميم هوية الورق على الملعب/الانتقالات/الترتيب + شاشة المباريات (ما زالت Placeholder).

## ملاحظات

- لوحة الإدارة منشورة على `https://kamsa-admin.162.35.15.216.nip.io`
  (حساب `admin@kamsa.test`)، وmigration `0011_admin_ops.sql` مطبّقة.
- تطبيق الأندرويد الحالي: **v1.2.1** (versionCode 2007).
- edge functions تُدار عبر systemd: `kamsa-functions.service`.
- السيرفر محدود الموارد (1 vCPU / 3.3GB) — ابنِ نسخة واحدة في كل مرة، وأوقف
  الحاويات غير الضرورية قبل البناء الثقيل.
- اختبارات المشروع الحالية: 75 Flutter، 125 pgTAP، 13 Deno.