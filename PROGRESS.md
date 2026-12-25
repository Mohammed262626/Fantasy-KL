# PROGRESS.md — KaMSA Fantasy KL

> **تنبيه تشغيلي (2026-12-19)**: **نُقلت البيانات إلى Supabase السحابي** (مشروع `KPL`
> `tkcxgnzqnwbzmodpnaeu`، منطقة eu-west-3، خطة **Free**). تم: pg_dump → تطبيق عبر
> Management API (schema + auth + data + 70 migration history)، إنشاء trigger
> `on_auth_user_created`، ضبط Auth (site_url/redirects/jwt_exp=3600/autoconfirm)، نشر
> الدوال الثلاث (`latest-release`/`publish-gameweek`/`push-send`) + أسرارها، وأُعيد توجيه
> التطبيق (`web.yml`, `APP_ENV`, `deadline-tick.sh`, `build_admin.sh`, `build_web.sh`).
> **حدود Free**: تعديل قوالب البريد ممنوع (SMTP للمشروع فقط) → رابط الاستعادة يصل
> بالإنجليزية الافتراضية؛ المشروع يُpause بعد 7 أيام خمول. **التحقق**: دخول
> `admin@admin.com` ✓، RPC ✓، الدوال ✓، realtime ✓، كل عدّادات الصفوف مطابقة للمصدر ✓،
> الويب المنشور وحزمة APK v2.6.9 (تجريبي) تشيران للسحابي ✓.
> **مؤقّت الموعد النهائي انتقل إلى pg_cron على السحابي** (`pg_cron`+`pg_net`، دالة
> `app.deadline_tick()`، مهمة `kamsa-deadline-tick` كل 5 دقائق — نجحت 200). **أُوقفت حاويات
> `supabase_*_Fantasy-KL` و`kamsa-functions.service`/`kamsa-deadline.timer`** (disabled،
> **الـvolumes محفوظة للتراجع**). **المنطقة الزمنية للسيرفر صارت `Africa/Tripoli` (EET +2)**.
> المصدر (Docker) **متوقف الآن** لكن يمكن إعادته بـ`docker start` + `systemctl enable --now`.

> **تنبيه تشغيلي (2026-12-18)**: **تم الانتقال إلى سيرفر جديد `51.91.124.82`**
> (`vps-54f52a06`، Debian 13، 2 vCPU / 3.7GB). كل شيء يعمل هناك: 12 حاوية supabase
> (db/kong/rest/auth/realtime/storage/pg_meta/edge_runtime/studio/analytics/vector/inbucket)
> + `caddy-caddy-1` + `portainer` (بياناته منقولة) + `dev-site-1`، ووحدتا systemd
> `kamsa-functions.service` + `kamsa-deadline.timer`. النطاقات الجديدة:
> `kamsa.51.91.124.82.nip.io` (التطبيق)، `kamsa-admin.…`، `supabase.…`، `portainer.…`،
> والجذر `51.91.124.82.nip.io` (ملفات ثابتة + قوالب البريد). الوصول: `ssh -i
> /root/.ssh/deploy_ed25519 root@51.91.124.82` (أو `debian` بكلمة `Sudansepsis@2026`).
> **السيرفر القديم** `162.35.15.216` أُبقي نسخة احتياطية باردة (يعمل عليه
> `supabase_db_Fantasy-KL` فقط). **تحذيران**: (1) لا تستخدم `supabase stop --no-backup`
> — يحذف volumes البيانات؛ (2) لا تشغّل `supabase start` أثناء عمل حاوية edge_runtime
> (تعارض اسم) — أوقف `kamsa-functions.service` أولاً. الدفعة (dump) محفوظة في
> `/root/migration/kamsa.dump` على السيرفر الجديد و`/tmp/opencode/migration/` محلياً.

## الهدف الحالي

**6 ورشات لتطبيق الجامعة** (`uni_main.dart`): (1) إعادة تنظيم لوحة الإدارة، (2) حالة
اللاعب (شك/إصابة/إيقاف)، (3) مشاهدة فرق المدراء الآخرين، (4) الإشعارات، (5) الإبلاغ عن
مشكلة، (6) إعادة تعيين كلمة المرور من الإدارة. جلسة تنفيذ مرحلة بمرحلة بعد تدقيق وخطة.
**المرحلة 1 (لوحة الإدارة) أُنجزت** (`ca9f15b`)؛ **المرحلة 2 (حالة اللاعب) أُنجزت**
(`0058` مطبّق حيّاً)؛ **المرحلة 3 (مشاهدة فرق المدراء) أُنجزت**؛ **المرحلة 4 (الإشعارات)
أُنجزت** (`0059` مطبّق حيّاً)؛ **المرحلة 5 (الإبلاغ عن مشكلة) أُنجزت** (`0060` مطبّق حيّاً)؛
**المرحلة 6 (نسيان كلمة المرور) أُنجزت** (`0061` مطبّق حيّاً). **الورشات الست مكتملة.**

**قرارات هذه الجلسة**: (أ) لوحة الإدارة بلا 5 أقسام فقط — Gameweeks · Teams & players ·
Matches · News · Reports — كل مهمة في مكان واحد. (ب) مرحلة المباراة **مشتقّة لا مخزّنة**
(`uni_match_stage`). (ج) سجل التدقيق عبر **triggers** على الجداول الحقيقية + نداء
`app.audit(...)` في RPC التشكيلة. (د) **لوحة إدارة الويب القديمة** (`app/lib/admin/`، التي
تخدم لعبة KaMSA القديمة على جداول `app.*`) **تُركت كما هي**؛ وطلب المستخدم **تخطّي** إنشاء
لوحة ويب للجامعة في هذه الجولة. (هـ) لا بناء APK/ويب في هذه المهمة.

> ملاحظة: تطبيق الجامعة = `public.uni_*` (96 فريقاً، 116 لاعباً، `uni_posts`، `uni_reports`).
> لوحة ويب الأدمن = `app.*` (لعبة قديمة منفصلة) — منتجان مختلفان، ومن هنا قرار (د).

## ما تم

- **تقرير إحصائيات الموسم TXT (2026-12-25)**: أُنشئ `KAMSA_FANTASY_KL_STATS.txt`
  (687 سطراً، 33KB) يشمل: نظرة عامة، البطل والمنصة وأبطال الجولات (مع التعادلات)،
  الترتيب العام الكامل 109 فرق، نشاط المدراء والانتقالات (شراء/بيع/صافي/خصم النقاط)،
  إحصائيات اللاعبين (مشاركة/دقائق/امتلاك/كابتن/قيمة/أهداف/CS/بطاقات/جدول 93 لاعباً)،
  إحصائيات الأندية ونتائج 9 مباريات وأبرز الأحداث. ملاحظة موثّقة داخل التقرير: سجل أحداث
  GW1 فارغ وB35 لعب مباراتين في GW3 فقد تختلف الأحداث عن `uni_player_stats` المعتمد.

- **احتساب GW5 + إشعارات النتائج + بث إعلان البطل (2026-12-25)**: `uni_calculate_gameweek(GW5)` →
  **109** فريقاً محسوباً (3–67 نقطة، متوسط 27.51)، GW5 `is_finished=true` ولا جولة حالية.
  بطل الترتيب العام: **اعقلها و توكل** (223 نقطة، 67 في الجولة الأخيرة؛ الوصيف الأساطير 196
  ثم Awab 194). `uni-notify-scan` أرسل إشعارات النتائج (109 إشعارات `result`) وإشعارات
  الأهداف المعلّقة (234 `goal`)، ثم `uni_admin_broadcast` بثّ إعلان البطل «🏆 بطل KaMSA
  Fantasy KL: اعقلها و توكل» إلى 109 مدراء و`uni-notify-scan` أرسل 83 push. لا توجد إشعارات معلّقة.

- **إدخال إحصائيات نهائي GW5: B33 3-3 B34 (2026-12-25)**: عبر RPCs الإدارة
  (`fixture 8f5072e6-5c46-4f0f-83fa-1640f5a16cbd`): تشكيلتا الفريقين والبدلاء، 15 حدثاً
  ونُشرت النتيجة **3-3** (بدون ترجيح). أهداف B33: صديق بابكر 12′ و78′ (أسيست منيب محمد)،
  منيب محمد 41′؛ بطاقات صفراء: صفوان تاج الدين 33′، عبد الوهاب خالد 55′؛ تبديلات B33:
  عبد الرحيم أبا يزيد→محمد اسماعيل 60′، محمد عبد الله→احمد عز الدين 68′،
  احمد عز الدين→عبد الرحمن احمد 75′، عبد الوهاب خالد→فتح الرحمن اسماعيل 80′.
  أهداف B34: عباس 25′ (أسيست جعفر)، ساجد 45′، حاتم 85′ (أسيست يهوذا)؛ تبديلات B34:
  محمد مأمون→محمد الرشيد 60′، معاذ حسين→حاتم 65′، الأمين→أحمد إبراهيم 72′.
  **افتراضات معتمدة من المستخدم**: دقائق افتراضية للأحداث (التقرير بلا دقائق)، النتيجة 3-3
  بدون ركلات ترجيح، وتصحيح تشكيلة B34: محمد مأمون بدلاً من حازم عبدالمنعم. حُذف صف إحصاء
  حازم القديم من `uni_player_stats` (علّة: `0057` أعاد تعريف `uni_match_admin_setup` بلا حذف
  إحصاءات اللاعبين المستبعدين التي أضافها `0053`). 29 صف إحصاء لـGW5.

- **نصف النهائي الثاني + احتساب GW4 + جدولة النهائي B33×B34 + الإشعارات (2026-12-23)**:
  - أُدخلت مباراة **B30 0-0 B34** (fixture `18c85ea2-f9a0-46ff-b99d-74e40354556f`) ونُشرت:
    تشكيلتا الفريقين + البدلاء، بطاقة صفراء محمد بشير 45′، بطاقة صفراء عباس 57′، تبديل B34
    بين الشوطين معاذ حسين→الأمين 45′ وتبديل محمد مأمون→أحمد إبراهيم 60′ (الوقت غير مسجّل
    فاعتُمد 60′)، تبديلا B30 56′ (بدر الزمان→مزمل عمر، باسل الجيلي→أمجد إسماعيل)،
    3 أحداث `pensave` لطارق (تصدّى 3 ركلات ترجيح) ورجل المباراة طارق 90′. التحويل من أوقات
    الساعة: الشوط الأول 3:45→4:06 (البطاقة عند 4:06=45′)، الشوط الثاني 4:14→4:43
    (4:21=56′، 4:22=57′). النتيجة 0-0 (B34 تأهل 3-0 ترجيحاً).
  - أُنشئت **GW5** (`8a46fd5d-c530-4062-81b6-1d9acd5f45cd`) بموعد نهائي `2026-12-24 05:00 UTC`
    (7:00 صباحاً بتوقيت طرابلس) والمباراة النهائية **B33×B34** (`8f5072e6-5c46-4f0f-83fa-1640f5a16cbd`)
    الخميس 24 ديسمبر `06:00 UTC` (8:00 صباحاً) على ملعب جامعة كسلا. الحد تلقائياً 6 لاعبين
    لكل من B33/B34 لأن GW5 فيها ناديان فقط.
  - `uni_calculate_gameweek(GW4)`: **108** فريقاً محسوباً (11–51 نقطة، متوسط 35.85)،
    GW4 `is_finished=true` وGW5 `is_current=true` مع +1 انتقال مجاني لكل فريق.
    أنشأ trigger الإشعارات 108 إشعار `result` و`uni-notify-scan` أرسل **85** push.
  - بثّ `uni_admin_broadcast` إعلان النهائي (B33×B34 الخميس 8:00 صباحاً، الديدلاين 7:00)
    إلى 109 مدراء ثم `uni-notify-scan` أرسل **86** push.

- **إصلاح النقاط المباشرة بعد إدخال المباراة (2026-12-21)**: migration
  `0073_uni_match_live_points.sql` (مطبّقة حيّاً ومسجّلة `0073 | uni_match_live_points`):
  `uni_match_recalc` صار يكتب `uni_player_stats.points` بنفس معادلة `uni_calculate_gameweek`
  (ظهور 1/2، أهداف حسب المركز 6/6/5/4، أسيست +3، شباك نظيفة 4/4/1/0، أصفر −1، أحمر −3)
  بدل تركها 0 حتى نهاية الجولة. أُعيد حساب مباراة GW4 B33 2-1 B31: النقاط المباشرة ظهرت
  (مبشر 6، مصطفى بدر الدين 6، عبد الوهاب خالد 5، محمد اسماعيل 5، ...).

- **بحث لوحة kamsa-admin (الويب) عن المدراء والبلاغات + نشر (2026-12-21)**:
  migration `0072_uni_admin_web_search.sql` (مطبّقة حيّاً ومسجّلة): `uni_admin_managers(p_limit, p_search)`
  بسقف 1000 صف وبحث بالبريد/اسم الفريق، و`uni_admin_reports(p_limit, p_search)` مع `team_name`
  للمُبلِّغ وبحث بالبريد أو اسم الفريق (admin فقط، اختُبرت حيّاً ثم حُذف صف الاختبار).
  `admin_providers.dart` (RPC بدل الجداول) + بحث بـdebounce في `managers_page.dart`/`reports_page.dart`
  مع حالة «لا نتائج» ونصوص AR/EN، واختبار `admin_web_search_test.dart` (نجح)، `flutter analyze` نظيف.
  commit `84d2e9f` مدفوع؛ `web.yml` run `50746353641` ✅ ونُسخت حِزمتا `kamsa-web`/`kamsa-admin`
  إلى `/srv/www/kamsa-web/` و`/srv/www/kamsa-admin/` (لم يتيسّر تحقق SSH/HTTP لاحقاً بسبب timeout الشبكة).
  (بحث الأدمن داخل التطبيق منجز سابقاً في `07d49de` ويظهر مع APK جديد.)

- **إدخال إحصائيات GW4: B33 2-1 B31 (2026-12-21)**: عبر RPCs `uni_match_admin_setup` (تشكيلتا
  B33 وB31 مع البدلاء)، `uni_match_admin_phase` ثم `uni_match_admin_add_event` ثم `uni_match_admin_publish`
  على fixture `8ab63788-3560-4ec1-a8c0-645171bec2e3` (السكربت `/tmp/opencode/enter_gw4_semi.py`):
  18 حدثاً — أهداف: مصطفى بدر الدين 56′، محمد اسماعيل 63′ (أسيست عبد الوهاب خالد)، مبشر 65′؛
  بطاقات صفراء: عبد الله عبد الناصر 1′، انس عبد الله 4′، صبري 15′، عبد الرحيم أبا يزيد 55′،
  مهنا محمد معلا 56′، مبشر 58′؛ تبديلات B33: منيب محمد→احمد عز الدين 54′، عبد الرحيم أبا يزيد→فتح الرحمن
  اسماعيل 57′، مصطفى بدر الدين→محمد اسماعيل 63′، عبد الوهاب خالد→عبد الرحمن احمد 67′؛ تبديلات B31
  (بالدقيقة 60′ باتفاق المستخدم): عبد الله عبد الناصر→محمد صلاح، عبد الباقي عبد العليم→يوسف إبراهيم؛
  رجل المباراة: مصطفى بدر الدين 70′. **افتراضات معتمدة من المستخدم**: محمد نور الدين→محمد معتصم (GK)،
  نيال→شيخ عبدالله، محمد بدر الدين→عبد الله عبد الناصر، مصطفى خالد→مصطفى حلبي. الفحص: المباراة `played`
  بنتيجة 2-1 منشورة، و28 صف `uni_player_stats` لـGW4 (النقاط المباشرة تُحدَّث الآن في recalc عبر `0073`).

- **بحث المدراء في لوحة الأدمن بالبريد/اسم الفريق (2026-12-20)**: migration
  `0071_uni_admin_managers_search.sql` (مطبّقة ومسجّلة): RPC `uni_admin_managers(p_limit, p_search)`
  للـadmin فقط يُرجع 127 مدراء مع `email` (من auth.users) و`team_name` (من uni_squads) و`pending_reset`،
  ويبحث على كل المدراء بدون حساسية لحالة الأحرف في البريد أو اسم الفريق. التطبيق: `uniManagersSearchProvider`،
  شريط بحث في `AdminManagersTab` بـdebounce 350ms مع زر مسح ورسالة «لا نتائج»، وعرض البريد واسم الفريق
  في صف كل مدير، ونصوص AR/EN، واختبار `uni_admin_managers_search_test.dart`. `flutter analyze` نظيف
  وكل الاختبارات (204) ناجحة. **يلزم نشر الويب (`web.yml`)** لتحديث لوحة الأدمن على الإنترنت.

- **إصدار 2.8.0 (توقع الفائز) + إشعار (2026-12-20)**: أُضيفت ملاحظات `2.8.0` في `uni_release_notes`؛
  نجح `android.yml` (full publish) و`web.yml`؛ نُشر `v2.8.0` مع `uni-v2.8.0-arm64.apk`، وأُرسل إشعار
  `update:2.8.0` إلى **108** مدراء ودُفع إلى **85** جهازاً.

- **ميزة توقع الفائز للمباريات — للمتعة فقط (2026-12-20)**: migration `0070_uni_match_predictions.sql`
  (مطبّقة ومسجّلة): جدول `public.uni_match_predictions` (RLS: قراءة توقّع المستخدم فقط) + RPC
  `uni_match_prediction(p_fixture)` (توقّعك + عدّادات الجمهور + حالة الإغلاق) و
  `uni_set_match_prediction(p_fixture, p_pick)` (home/draw/away، يُقبل ويُعدَّل حتى صافرة البداية فقط،
  يرفض `predictions_closed` بعدها). التطبيق: `MatchPredictionCard` أعلى تبويب Facts في
  `match_details_screen.dart` مع `uniMatchPredictionProvider` ونصوص AR/EN، واختبار
  `uni_match_prediction_test.dart`؛ `flutter analyze` نظيف وكل الاختبارات (203) ناجحة.
  اختُبر RPC حيّاً ثم حُذف صف الاختبار. **لم يُنشر إصدار تطبيق بعد** (الميزة تحتاج APK جديد).

- **رفع أسعار أكثر اللاعبين اختياراً 20% + تنبيه (2026-12-20)**: بعد سؤال المستخدم اختير تعريف «الأكثر اختياراً»
  = اللاعبون الموجودون في **20 تشكيلة أو أكثر** (23 لاعباً). رُفع سعر كل منهم 20% مع تقريب لخانة واحدة وسقف 15.0،
  وضُبط `price_change` بالفرق (0.8–1.8). أُرسل إشعار `price_change` («تحديث أسعار اللاعبين») إلى **108** مدراء،
  ودفعه `uni-notify-scan` إلى **85** جهازاً. لم يتغيّر `purchase_price` في التشكيلات القائمة (البيع ما زال على سعر الشراء).

- **GW4 نصف النهائي + حد 6 لاعبين للفريقين المتأهلين + «ما الجديد» (2026-12-20)**:
  - migration `0069_uni_final_round.sql` (مطبّقة حيّاً ومسجّلة في `schema_migrations`):
    `uni_final_club_ids(gw)` (ناديا النهائي فقط عند وجود مباراتين بناديين مختلفين تماماً)،
    `uni_club_limit_for_gw`، `uni_club_limits()` RPC (6 للناديين المتأهلين في النهائي، و4 لغيرهم)،
    وتحديث `uni_create_squad`/`uni_apply_transfers` لفرض الحد ديناميكياً (`max_6_per_club`/`max_4_per_club`).
    جدول `public.uni_release_notes` + RPC `uni_whats_new(p_version, p_lang)` مع ملاحظات **2.7.0** بالعربية/الإنجليزية.
  - GW4 أُنشئ (`5b0164ac-511c-4f68-a919-bfebb8007e6b`، deadline `2026-12-21 12:30 UTC`، `is_current=true`):
    B33 × B31 (`2026-12-21 13:30 UTC`) وB30 × B34 (`2026-12-22 13:30 UTC`) على `ملعب جامعة كسلا`،
    مع +1 انتقال مجاني لكل الفرق (`free_transfers` 1..5). الحد الحالي 4 لكل الأندية (لا نهائي بعد).
    اختُبر الحد 6 داخل معاملة مع rollback (قبول 5 و6 ورفض السابع بـ`max_6_per_club`) ثم تأكيد بقاء المباريات والفرق.
  - التطبيق: بروفايدر `uniClubLimitsProvider` من `uni_club_limits()` واستخدامه في `transfers_tab`/`replacement_screen`/`squad_screen`
    (مع رسائل `max_6_per_club`/`Max 6/batch`)، وشاشة «ما الجديد» (`app/lib/uni/update/whats_new.dart`) تُعرض مرة واحدة لكل إصدار
    من `UniShell.initState` بعد الإطار الأول وبعد تخطي بوابة التشكيلة. `flutter analyze` نظيف واختبار `uni_whats_new_test.dart` ينجح.
  - commit `d14fd73` مدفوع؛ CI: `android.yml` (v2.7.0 full publish) ✅ ونشر `v2.7.0` (APK arm64) ✅، و`web.yml` ✅.
    فشل CI للـpush هو دَين pgTAP المعروف (17 فشلاً في 5 ملفات). أُرسل إشعار التحديث `update:2.7.0` لـ**108** مدراء.
    (`build_apk.sh` يمرّر `--build-name=2.7.0`، لذا `PackageInfo.version` في APK v2.7.0 يساوي `2.7.0` وتطابق ملاحظات الخادم).

- **الترحيل إلى Supabase السحابي `KPL` (2026-12-19)**: أُنشئت dump ملفات (`pg_dump --inserts`
  لأن Management API يرفض COPY المضمّن) وفُصلت schema/data، ورُتّبت بحسب الاعتماديات:
  `app_s_core` → `pub_s_core` → `app_s_view`/`pub_s_view` → `app_s_fk`/`pub_s_fk` →
  `app_s_tail`/`pub_s_tail` (الـGRANTs والـviews المتقاطعة) → `auth_i` → `pub_d` → `app_d`.
  تجنّب المشاكل: `ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin` مرفوض (تخطّي)، إعادة
  التحميل مع `disable trigger user` لأن trigger التدقيق أضاف صفوفاً، وFK واحد متقاطع
  (`app.uni_push_marks → public.uni_gameweeks`) فرض تحميل public قبل app. الملفات:
  `/tmp/opencode/{apply.py,split_deps.py,q.py,hosted/*.sql}` ونسخة على السيرفر الجديد
  `/root/migration/hosted/`.
- **إعادة توجيه التطبيق إلى السحابي (2026-12-19)**: `4eb76df` — `web.yml` (URL + المفتاح
  الافتراضي)، سر GitHub `APP_ENV`، `supabase/deadline-tick.sh`، `app/tool/build_admin.sh`،
  `app/tool/build_web.sh`، وتعليق في `app/lib/web_main.dart`. **تُرك `config.toml` كما هو**
  (يخصّ الإصدار المحلي/التراجع)، و`tool/apply_auth_smtp.sh` بلا تغيير (SMTP للمشروع فقط في Free).
- **نقل مؤقّت الموعد النهائي إلى pg_cron + إيقاف Docker (2026-12-19)**: ثُبّتت إضافتا
  `pg_cron` و`pg_net` على السحابي، وأُنشئت دالة `app.deadline_tick()` (تستدعي
  `public.uni_advance_gameweeks()` ثم `net.http_post` لـ`push-send` بنوعَي
  `deadline-scan`/`uni-notify-scan` مع هدر `x-kamsa-secret`)، وجُدولت مهمة
  `kamsa-deadline-tick` كل 5 دقائق. أول تشغيل 23:50 نجح وردّت الدعوتان 200 (لا شيء معلّق).
  ثم أُوقفت حاويات `supabase_*_Fantasy-KL` الثمانية و`kamsa-functions.service` +
  `kamsa-deadline.timer` (disabled) مع **إبقاء الـvolumes**؛ حاوية `edge_runtime` اختفت
  تلقائياً. الملفات: `/tmp/opencode/{deadline_tick.sql,schedule_tick.sql,push_secret}`.
  ضُبطت منطقة السيرفر الزمنية إلى `Africa/Tripoli` (`timedatectl set-timezone`).

- **الانتقال إلى السيرفر الجديد `51.91.124.82` (2026-12-18)**: نُقلت قاعدة البيانات
  (`pg_dump -Fc` → 1.2MB) واستُعيدت كاملةً (121 مستخدم، 106 فريق، 563 إشعار، 4440 اختيار،
  80 صف إحصاء، 192 نتيجة، 70 migration — مطابقة تماماً للقديم). نُسخت كل الحاويات:
  supabase الـ12 + caddy + portainer (مع `portainer_data`) + dev-site (`/srv/dev` +
  صورة `dev-site:latest`، `.env` محدّث للنطاق الجديد). النطاقات على nip.io الجديدة مع
  شهادات Let's Encrypt عبر Caddy، وأُعيد تطبيق SMTP Gmail + قوالب البريد العربية
  (`tool/apply_auth_smtp.sh`). أُغلق منفذ Postgres **54322** (و54323/54324/54327/54329)
  عن الإنترنت بقاعدة DROP في جدول `raw/PREROUTING` (قبل الـDNAT — قواعد INPUT/DOCKER-USER
  لا تُطابق لأن DNAT يغيّر المنفذ) مع `netfilter-persistent`. حُدّث سر GitHub `APP_ENV`
  إلى `https://supabase.51.91.124.82.nip.io` وأُعيد بناء الويب + APK **v2.6.8**.
  ملاحظة: `supabase start` أعاد تطبيق كل الـmigrations عند أول تشغيل لأن `stop --no-backup`
  حذف الـvolume؛ أُعيد الاستعادة (`/root/migration/restore_v2.sh`).
- **نقل المشروع بالكامل + الأسرار + سجل الجلسات (2026-12-18)**: نُقل مجلد المشروع كاملاً
  `~990MB` عبر rsync (بما فيه `.env` و`app/.env` و`backups/` وملفات APK والصور — أي ملفات
  git-ignored أيضاً). نُقل مشروع **sepsis** (`/srv/dev` + `/srv/dev/supabase` + `node_modules`
  + `dist`, 266MB) مع **إبقاء** `.env` الجديد (`PUBLIC_SUPABASE_URL` للنطاق الجديد).
  نُقلت الأسرار والإعدادات: `/root/secrets/`, `/root/client_secret.json`, `/root/.ssh/*`
  (`deploy_ed25519`, `pad_tunnel`), `/root/.config/gh` (`gh auth status` ✓),
  `/root/.supabase`, `/root/.gitconfig`, `/root/.bashrc|.profile|.zshrc`,
  `/root/connect-pad.sh`, `/root/pad-tunnel.sh`, `/root/.bash_history`.
  نُقل **سجل OpenCode**: `/root/.local/share/opencode` (نسخة `.backup` متسقة من
  `opencode.db` — 31 جلسة، 2667 رسالة، integrity ok)، `/root/.config/opencode`،
  `/root/.opencode` (الملف التنفيذي `opencode` v2.4.1). أُضيف `PATH=/root/.opencode/bin`.
  نُقلت **سلسلة أدوات Flutter**: `/opt/flutter` (2.3GB، v3.44.9) + `/root/.pub-cache`
  (747MB) — `flutter --version` يعمل على الجديد. **لم يُنقل** `/opt/android-sdk` و
  `/root/.gradle` (6.9GB) لأن بناء APK يتم في CI فقط؛ يمكن نسخهما لو لزم بناء محلي.
  **دفعة ثانية (نقل «كل شيء»)**: `/opt/android-sdk` (3.0GB، `adb` يعمل) + `/root/.gradle`
  (3.9GB) + كل ما بقي في `/root` (`.hermes` 3.9GB، `.vscode-server`، `.cache`، `.dartServer`،
  `.npm`، `.deno`، `.monkeyssh`، `.android`، `.dotnet`، `.docker`، `.copilot`، `.bun`،
  `.gnupg-interserver`، ملفات dotfiles) — 12.6GB إجمالاً. دُمجت مفاتيح `authorized_keys`
  القديمة (5 مفاتيح: mo@Debian، mohamed@MoSalah، github-actions-deploy، pad، pad-tunnel)
  في الجديد مع الحفاظ على الوصول. `/opt/android-sdk` + `.gradle` يعني أن بناء APK محلياً
  صار ممكناً أيضاً (لكن القاعدة تبقى: البناء في CI). القرص: 31G/40G (6.6G حرّة؛ يمكن تقليم
  `.cache/ms-playwright`+`huggingface` لتوفير ~1.3GB عند الحاجة). أُضيفت صور Docker الناقصة
  (`node:24-alpine`، `pg_prove:3.36` للـpgTAP) — الآن كل صور القديم موجودة. حجوم volumes
  متطابقة (`supabase_storage` فارغ 12K في الاثنين = لا ملفات مرفوعة). **بروتوكول SSH**: كان
  الجديد يسمح بالمفاتيح فقط وفيه `PermitRootLogin` افتراضي (prohibit-password)؛ جُعل مطابقاً
  للقديم — نُسخ تجزئة كلمة سر root من القديم، وفُعّل `PermitRootLogin yes` +
  `PasswordAuthentication yes`، ثم `systemctl restart ssh` (تحقّق: دخول `debian` بكلمة السر
  ينجح). هذا ضروري لتطبيق **MonkeySSH** الذي يدخل بـSSH ثم يشغّل `monkeymux serve`
  (`/root/.monkeyssh/bin/monkeymux/0.1.309/` موجود على الجديد + رمز `/root/.local/bin/monkeymux`).
  ⚠️ أمنياً: كلمة سر root مفتوحة على IP عام — يمكن الرجوع إلى المفاتيح فقط لاحقاً.
  **كلمة سر root على الجديد** (2026-12-19): تجزئة القديم غير قابلة للاستخراج (yescrypt)، فضُبطت
  كلمة سر root على **نفس كلمة سر المستخدم `debian`** (`Sudansepsis@2026`) وتحققت حيّاً بدخول
  فعلي (ودخول المفتاح لا يزال يعمل). ⚠️ لا يوجد `fail2ban` على السيرفر — يُنصح بتثبيته أو
  إرجاع SSH إلى المفاتيح فقط إذا كان الهجوم/التخمين محتملاً.
  **opencode على الجديد**: ثُبّت بالمثبّت الرسمي (`/tmp/install-opencode.sh`) → **v2.6.4**
  في `/root/.opencode/bin/opencode` (القديم كان v2.4.1)، و`PATH` في `.bashrc` سليم
  (`bash -ic "opencode --version"` ⇒ v2.6.4)، والإعداد `~/.config/opencode` + 31 جلسة في
  `~/.local/share/opencode` كما هي. **متاح لكل المستخدمين**: نُسخ الملف التنفيذي أيضاً إلى
  `/usr/local/bin/opencode` (v2.6.4) — يعمل لـ`root` و`debian` عبر PATH الافتراضي.
- **تحقّق شامل من APK v2.6.8 على السيرفر الجديد (2026-12-19)**: فُحص الملف المنشور
  (`gh release download v2.6.8`) → `.env` المدمج يحمل `SUPABASE_URL=https://supabase.51.91.124.82.nip.io`
  و`SUPABASE_PUBLISHABLE_KEY=sb_publishable_ACJW…` (نفس مفتاح الإصدار المدمج). ثم اختبار حيّ
  خارجي على كل المسارات التي يستخدمها التطبيق: `auth/v1/health` 200، **دخول فعلي**
  (`admin@admin.com`) أعاد access_token صالحاً، REST على `uni_gameweeks`/`uni_clubs`/
  `uni_players` 200 ببيانات حقيقية، RPC `uni_status_gameweek` أعاد **GW3**،
  `functions/v1/latest-release` أعاد v2.6.8 ورابط الأصل، `storage/v1/bucket` 200،
  وRealtime WebSocket **101 Switching Protocols** (الاختبار يفشل على HTTP/2، لازم `--http1.1`).
  شهادة TLS من Let's Encrypt صالحة حتى 2027-03-18. **المتبقّي**: تأكيد على جهاز فعلي.
- **حادثة نفاد ذاكرة على السيرفر الجديد + إصلاح (2026-12-19)**: عند محاولة فتح `opencode` على
  الجديد ظهر «لا يفتح» — السبب لم يكن التثبيت بل **نفاد الذاكرة**: لا يوجد **swap** إطلاقاً،
  و12 حاوية supabase + `hermes-gateway` (~900MB) + `analytics/logflare` (BEAM ~670MB) على
  3.8GB فقط. `dmesg` أظهر **oom-kill** لـ`hermes` وارتفع load average إلى **128** فتوقّف
  sshd نفسه (banner exchange timeout) وتوقفت المواقع مؤقتاً. **الإصلاح**: (1) إنشاء
  `/swapfile` بحجم **4GB** دائم في `/etc/fstab` + `vm.swappiness=10`؛ (2) إيقاف حاويات
  التسجيل غير اللازمة عن التطبيق: `analytics`/`vector`/`studio`/`inbucket` (11 حاوية تعمل
  الآن بدل 15)؛ (3) قتل عمليات `opencode` المعلّقة. النتيجة: available من **68MB → ~840MB**،
  load من 128 → 18، وكل المسارات 200، و**opencode يفتح فعلاً** على الجديد كـ`root` في
  `/root/projects/Fantasy-KL` (اختبار TUI حقيقي). ⚠️ مهم: شغّل `opencode` كـ**root** لأن
  الإعداد والمصادقة والجلسات الـ31 في `/root`؛ أما كـ`debian` فليس لديه تسجيل دخول مزوّد.
  لإعادة تشغيل حاوية: `docker start supabase_analytics_Fantasy-KL` (لكن راقب الذاكرة).
  النتيجة: السيرفر الجديد بديل كامل (مشروع + أدوات + أسرار + جلسات)، القديم نسخة باردة.
- **تبويب «الحالة» (المزيد) — ديناميكي وجولة الخادم (2026-12-16)**: كان التبويب يفتح على
  آخر جولة **مُحتسبة** فيتأخّر عن الجولة الجارية. الآن الخادم يختار الجولة عبر دالة جديدة
  `uni_status_gameweek()` (`0068` مطبّق حيّاً): أحدث جولة مضى ديدلاينها (تُلعب/انتهت)، وإلا
  الجولة الحالية، وإلا الأحدث. أُضيف شريط اختيار (سابق/تالٍ + قائمة منسدلة) أعلى التبويب على
  غرار تبويب النقاط، ويقرأ `uniStatusGwIdProvider` (StateProvider) مع افتراضي الخادم. كل بطاقات
  التبويب تُجلب بالـ RPC حسب `gw.id` (server-side كما هو). تحقّق حيّ: الدالة تُعيد **GW3**.
  `flutter analyze` نظيف و`flutter test` **198/198**. **نُشر**: `web.yml` run `49813892496`
  (Pages + نسخة الخادم، `main.dart.js` متطابق sha256 `99c6e7d4…`) و`android.yml` run
  `49813897875` → إصدار **v2.6.7** (`uni-v2.6.7-arm64.apk`). (`d8e2ff1`)

- **تصحيح بيانات لوحة الإدارة الويب — المرحلة 1/3 (2026-12-14)**: لوحة `app/lib/admin/`
  كانت تقرأ **views التوافق للعبة الورقية** (`gameweeks`=2، `players`=81، `fixtures`=4،
  `leaderboard`=0) بدل جداول الجامعة (`uni_gameweeks`=3، `uni_players`=116، `uni_clubs`=6،
  `uni_fixtures`=6، `uni_player_stats`=52)، فتظهر ناقصة/غير مطابقة. **التصميم مُجمَّد** (نفس
  `K` + Tajawal + `AdminCard`/`AdminStatCard`/`adminField`/RTL) — تغيّرت البيانات والأفعال
  والتسميات فقط.
  - **طبقة بيانات جديدة** `lib/admin/admin_providers.dart`: providers على `uni_gameweeks`
    (`number/deadline/is_current/is_finished/transfers_locked`)، `uni_clubs`، `uni_players`،
    `uni_fixtures`، `uni_match_overview` (المرحلة)، `uni_player_stats` (مفتاح
    `gameweek_id,player_id`)، عدّ المدراء (`profiles.role='manager'`)، عدّ التشكيلات عبر
    `uni_general_standings`؛ + `selectedGwProvider` (الجولة المختارة المشتركة).
  - **Dashboard**: بطاقات المدراء/التشكيلات/مباريات الجولة/حالة الجولة/الديدلاين/حالة
    الانتقالات؛ أفعال `uni_calculate_gameweek`، قفل/فتح الانتقالات، «تعيين كجولة حالية»،
    «إنهاء/إعادة فتح الجولة».
  - **الجولات**: قائمة/إضافة/تعديل/حذف على `uni_gameweeks` (تحذير عند الحذف مع المباريات
    والإحصائيات)، شارات حالية/منتهية/انتقالات مقفلة.
  - **المباريات**: `uni_fixtures` لكل جولة (الفريقان من `uni_clubs`، الملعب، الحكم، الحالة،
    الأهداف، وقت الانطلاق) + شارة المرحلة من `uni_match_overview`.
  - **اللاعبون والفرق**: `uni_players` (المركز/السعر/الحالة/الخبر/ملاحظة/جولة العودة/صور
    `photo_url`/متاح في السوق) + الفرق من `uni_clubs` + «رفع الأسعار»
    (`uni_admin_apply_price_change`).
  - **الإحصائيات**: جدول لكل لاعب على `uni_player_stats` (دقائق/أهداف/صناعة/شباك نظيفة/
    أصفر/أحمر) بحفظ دفعي `upsert onConflict: gameweek_id,player_id` + احتساب الجولة.
  - **التحقق**: `flutter analyze` نظيف، الاختبارات كلها تمر (193)، وكل استعلام REST أُجري
    كأدمن عبر `admin@admin.com` وأرجع صفوفاً سليمة.
  - **المرحلة 2/3 مطبّقة ومنشورة أيضاً (`09ee000`)**: ثلاثة أقسام جديدة في نفس التصميم —
    **الأخبار** (`uni_posts`): نشر/تعديل/تثبيت/حذف + بث push عند النشر؛ **البلاغات**
    (`uni_reports`): إغلاق/إعادة فتح/حذف؛ **المدراء** (`profiles.role='manager'`): إصدار
    كلمة مرور مؤقتة عبر `uni_admin_reset_password`. الراوتر صار 8 أقسام. نُشر عبر CI
    (`web.yml` run 49352034678) على Pages والخادم معاً (البصمة `uni_posts`/`uni_admin_reset_password`).
  - **المرحلة 3/3 مطبّقة ومنشورة أيضاً (`a5bc095`)** — محرر أحداث المباراة أُعيد بناؤه في
    تصميم `K` (لأن محرر التطبيق `match_editor_screen.dart` ~1300 سطر يبني بواجهة `Uni`):
    صفحة `lib/admin/pages/match_editor_page.dart` — ترويسة (الفريقان/النتيجة/شارة المرحلة)،
    أزرار المراحل مع دقيقة قابلة للتعديل (`uni_match_admin_phase`)، بطاقتا تشكيل الفريقين
    وحوار الإعداد (11 أساسي + حارس واحد عبر `uni_match_admin_setup`)، خط الأحداث
    إضافة/تعديل/حذف (`_add_event`/`_edit_event`/`_delete_event`)، تراجع (`_undo`)،
    تنبيه إيقاف عند الحمراء (`uni_players.status='suspended'`)، نشر/إعادة فتح
    (`_publish`/`_reopen`)، وتخطيط رسائل RPC القصيرة إلى عربية. أُضيفت 4 providers في
    `admin_providers.dart` (`adminFixtureProvider`, `adminMatchStateProvider`,
    `adminMatchLineupsProvider`, `adminMatchEventsProvider`)، ونقطة دخول «محرر المباراة»
    من كل صف مباراة في `fixtures_page.dart`. `flutter analyze` نظيف، 193 اختباراً تمر،
    كل الاستعلامات الأربعة أُجريت كأدمن. نُشر عبر CI (`web.yml` run 49402221012) على Pages
    والخادم (البصمة `uni_match_admin_phase`/`uni_match_admin_publish` على الطرفين).
  - **اكتمل تصحيح لوحة الإدارة الويب (3 مراحل).**

- **إدخال مباراة الجولة 2 يدوياً (B34 2–1 B12) (2026-12-14)**: أُدخلت المباراة
  `53ae6fe2-7c12-4041-9cf4-64ff15bf3c2f` (Batch 34 × Batch 12 Labs) عبر RPCs الإدارة:
  تشكيلتان (22 أساسي + 6 بدلاء) → انطلاق (`phase=first`) → 14 حدثاً (هدفا المضيف د13/د27،
  هدف الضيف د15، 6 تبديلات، 4 كروت صفراء، صفراء ثانية د76، رجل المباراة د90) →
  نهاية (`phase=full`) → نشر. النتيجة المخزّنة **2–1**، الحالة `played`، `is_published=t`،
  وأُعيد احتساب `uni_player_stats` (دقائق/أهداف/صناعة/كروت). تم تأكيد خرائط الأسماء غير
  الحرفية مع المستخدم قبل الحفظ (ساجد عاطف→ساجد، جعفر محجوب→جعفر، عباس أحمد→عباس،
  مازن نورالدين→مازن نور الجليل، محمد عبدالله→محمد عبده، وائل→وائل عبدالله، خيرالله→خير الله رضا).
  سكربت الإدخال: `/tmp/opencode/enter_match.py` (لم يُحفظ في الريبو).
  - **إشعار push بنتيجة المباراة (إرسال يدوي)**: عبر `uni_admin_broadcast`
    («📣 تم رفع نتيجة مباراة اليوم» / «Batch 34 2–1 Batch 12 Labs — النتيجة منشورة الآن…» /
    route `/fixtures`) → 104 صفّاً في `uni_notifications`، ثم `uni-notify-scan` أرسل **86**
    push حالاً (الباقي بلا توكن جهاز). لا يتكرر الإرسال (`pushed_at`) ولا تتكرر الرسالة
    (`dedupe_key`). يذكّر: النشر وحده لا يولّد إشعاراً — الإشعار اليدوي هو ما يبلّغ المدراء.

- **احتساب الجولة 2 وإشعارات النتائج (2026-12-16)**: الجولة 2 (`88fbea7f-f3cf-4419-9ecb-26fad1e970e2`)
  احتُسبت عبر `uni_calculate_gameweek` → **99** نتيجة فريق (`uni_squad_results`)، `is_finished=t`،
  والجولة الحالية بقيت 3. النطاق −12 إلى 19 (متوسط 7.7). ثم `uni-notify-scan` أرسل **83** push
  من **99** إشعار نتيجة (الباقي بلا توكن). المتصدّرون: العذابة واولاد الحلة 19، ثم اعقلها وتوكل
  والمحب لي 34 والجلادين وkirto 17.
  - **تنبيه/ملاحظة**: المستخدم ذكر أن الجولة 2 فيها مباراتان: واحدة لعبت (B34×B12) والثانية
    (**B31×B35**) أُجّلت. لكن **B31×B35 غير موجودة في `uni_fixtures` أصلاً** (حُذفت/لم تُنشأ)،
    فلا تظهر في التطبيق ولا في الجدول. الاحتساب صحيح لأن المؤجَّلة = 0. لو أراد المستخدم ظهورها
    «مؤجّلة» فيجب إضافتها كصف `status='postponed'` في الجولة 2 (لم يُطلب، ولم يُنفَّذ).

- **تمديد ديدلاين الجولة 3 + إشعار (2026-12-16)**: الجولة 3 (`adff5a42-e93f-4317-9427-c530e4d9e31b`)
  كان ديدلاينها 12:30 UTC (2:30م) وقد مضى. رُفع إلى **13:30 UTC = 3:30م** (توقيت السودان UTC+2؛
  والمباراة الأولى B33×B12 تنطلق 13:30 UTC أيضاً).
  - **مهم**: كان `uni_squad_picks` للجولة 3 **مُجمَّداً مسبقاً** (1560 صفاً) لأن الديدلاين القديم مضى،
    و`uni_snapshot_picks` لا يُعاد كتابته أبداً. لذلك **حُذفت لقطات الجولة 3** كي تُلتقط من
    `uni_squad_players` من جديد عند الديدلاين الجديد (وإلا لتجاهلت الاحتسابُ أي تعديل جديد).
    `uni_squad_players` (1560) = لقطات الجولة 3 (1560) قبل الحذف، فلا فقدان بيانات.
  - إشعار `uni_admin_broadcast` بعنوان «⏰ تم تمديد ديدلاين الجولة 3» → 104 صف، و`uni-notify-scan`
    أرسل **84** push فوراً.
  - **إشعار تحديث التطبيق (2026-12-16)**: `uni_admin_broadcast` بعنوان «🔄 حدّث التطبيق — إصدار 2.6.6»
    (route `/update`) → 104 صفاً، و`uni-notify-scan` أرسل **84** push فوراً (20 مديراً بلا device token).
  - **جولة 2 — التبديل التلقائي مُطبَّق**: `uni_calculate_gameweek` يستدعي `uni_score_squad`
    (يقرأ اللقطات ويطبّق `uni_autosubs`) ويكتبها في `uni_squad_subs` → **83** تبديلاً في **54** فريقاً.
  - **نقاط فريق الأدمن = 5**: من 3 لاعبين لعبوا في مباراة الجولة 2 الوحيدة (B34×B12): مازن نور الجليل
    (B12، 2) + خير الله رضا (B12، 1) + الكابتن حاتم (B34، 1×2=2). البقية أصفار لأن أنديتهم
    (B31/B35/B30/B33) لم تلعب في الجولة 2 (المباراة الثانية مؤجّلة/غير مُدخلة)، والبدلاء كلهم 0 دقيقة
    فلا تبديل. سبب ظهور «كلهم أصفار» في التطبيق: تبويب النقاط يفتح افتراضياً على الجولة الجارية (3)
    التي لا إحصاءات لها بعد — يجب التبديل إلى الجولة 2.

- **إصلاح فتح تبويب النقاط على جولة جارية فارغة (2026-12-16)**: كان `PointsTab._defaultIndex`
  يفضّل الجولة «الجارية» (`isLive`: مضى ديدلاينها ولم تُحتسب) حتى لو لم تبدأ مبارياتها، فيرى
  الجميع ملعباً أصفاراً بعد احتساب الجولة السابقة. الآن يُفضّل الجولة الجارية **فقط** إن كانت
  `uni_player_stats` تحوي صفوفاً بدقائق > 0، وإلا يعود لآخر جولة مُحتسبة. الملف:
  `app/lib/uni/home/points_tab.dart` (يقرأ `uniPlayerStatsProvider`). اختباران جديدان في
  `app/test/uni_home_test.dart` (الجولة الجارية الفارغة، والجولة الجارية بعد بدء المباريات).
  `flutter analyze` نظيف و`flutter test` 195/195.
  - **النشر لكل المستخدمين**: `web.yml` run `49801146029` (نجح، من `44764c7`) → Pages
    (`.../Fantasy-KL/app/`) + نسخة الخادم عبر `app/tool/fetch_web.sh 49801146029`
    (`/srv/www/kamsa-web` و`/srv/www/kamsa-admin`). و`android.yml` run `49801151227` (نجح بعد
    إعادة تشغيل بسبب خطأ شبكي عابر: Maven 429) → إصدار **v2.6.5** (APK موقّع بنفس الشهادة
    `5C:45:AF:…:F3`). كلا البناءين من نفس الـcommit.
  - **تحقّق فعلي**: الآن 12:59 UTC، ديدلاين الجولة 3 (13:30 UTC) لم يمضِ بعد → الجولة 3 ليست
    `isLive` → التبويب يفتح على الجولة 2. وبعد 13:30 تصير الجولة 3 جارية لكن بلا إحصاءات → يبقى
    على الجولة 2 حتى تُدخل دقائق المباريات.

- **إعادة تعيين كلمة المرور بالبريد (Gmail SMTP) (2026-12-14)**: بدل مسار واتساب فقط،
  صار «نسيت كلمة المرور» يرسل **رابط إعادة تعيين** عبر Supabase Auth.
  - **الخادم**: `supabase/config.toml` → `[auth.email.smtp]` = `smtp.gmail.com:587`،
    المرسل = `muhasalahms@gmail.com`؛ `site_url`/`additional_redirect_urls` = تطبيق الويب
    على GitHub Pages (مع رابط الخادم كبديل).
    بيانات الدخول في `supabase/.env` (وضع 600، متجاهَل في git) كـ`SMTP_USER`/`SMTP_PASS`
    (كلمة مرور تطبيق Gmail، 16 حرفاً).
  - **التطبيق بلا إعادة تشغيل كامل**: `tool/apply_auth_smtp.sh` يعيد إنشاء حاوية
    `supabase_auth_Fantasy-KL` **وحدها** (نفس الصورة/الشبكة/الوسوم/الـhealthcheck) مع
    متغيّرات SMTP، ويحوّل روابط البريد من `127.0.0.1:54321` إلى
    `https://supabase.162.35.15.216.nip.io/auth/v1/verify`. لا `supabase start` (خطر OOM).
  - **التدفّق**: تحويل المصادقة إلى **implicit** (بدل PKCE) كي يعمل الرابط المطلوب من
    تطبيق أندرويد عند فتحه في أي متصفّح. الرابط يعيد التوجيه إلى جذر تطبيق الويب
    (`https://mohammed262626.github.io/Fantasy-KL/app/`) لأن توجيه الويب hash-based؛ `uniRecoveryPending`
    في `settings.dart` يُلتقط من `Uri.base` في `web_main.dart` ثم يوجّه الراوتر إلى
    `/change-password` حتى حفظ كلمة المرور.
  - الملفات: `app/lib/uni/auth/auth_screen.dart` (إرسال البريد + ورقة تأكيد مع واتساب كبديل)،
    `app/lib/uni/router.dart`، `app/lib/web_main.dart`، `app/lib/core/supabase.dart`،
    `app/lib/uni/auth/change_password_screen.dart`، `app/lib/uni/widgets.dart` (أزرار الورقة
    `Wrap` بدل `Row` لتفادي الفيض)، `app/lib/l10n/app_strings.dart` (نصوص عربية).
  - **الفحوص**: `flutter analyze` نظيف؛ **193 اختبار Flutter** خضراء (حُدّث
    `uni_password_reset_test.dart` + حالة «أدخل بريدك أولاً»). تحقّق SMTP مباشر (250)،
    وإرسال فعلي إلى `muhasalahms+kamsatest@gmail.com` (مستخدم اختبار)، و`/auth/v1/verify`
    أعاد **303** إلى `https://mohammed262626.github.io/Fantasy-KL/app/#access_token=…&type=recovery`.
  - **ملاحظات**: `GOTRUE_MAILER_EXTERNAL_HOSTS` يشمل المضيفين (Pages + الخادم) لإسكات
    تحذير GoTrue. خطأ أولي `535 BadCredentials` سببه حرف ناقص في كلمة المرور المخزّنة (15 بدل 16).

- **تطبيق الويب على GitHub Pages + بناء APK في CI (2026-12-14)**: الخادم (1 vCPU) لم يعد
  يبني الويب ولا الـAPK.
  - `.github/workflows/web.yml`: أربع بنيات (نسختان للخادم بـ`--base-href /` وأخريان
    لـPages بـ`--base-href /Fantasy-KL/app/` و`/Fantasy-KL/admin/`)، ثم مهمة نشر Pages.
    الصفحة التعريفية `docs/` تبقى في جذر الموقع. مصدر Pages تحوّل من `main:/docs` إلى
    **GitHub Actions** (`gh api -X PUT .../pages -f build_type=workflow`).
    الروابط: `/` = الصفحة التعريفية، `/app/` = تطبيق الجامعة، `/admin/` = لوحة الإدارة.
  - `.github/workflows/android.yml`: يبني APK arm64 على runner وينشر الإصدار.
    سرّان في المستودع: `DEBUG_KEYSTORE_BASE64` (نسخة base64 من
    `/root/.android/debug.keystore` — الإصدارات موقّعة بمفتاح debug، فيجب أن تتطابق البايتات
    وإلا رفض أندرويد الترقية فوق التطبيق المثبّت) و`APP_ENV` (محتوى `app/.env` لأنه يُحزَم
    كأصل). التشغيل: `gh workflow run android.yml -f version=2.6.4`.
  - `app/lib/uni/settings.dart`: `kUniWebAppUrl` = `https://mohammed262626.github.io/Fantasy-KL/app/`.
    `tool/apply_auth_smtp.sh` صار يقبل `ALLOW_URLS` و`MAILER_HOSTS` (استُعملا لتمرير رابط Pages).
    `docs/index.html`: زر «العب في المتصفح» → `app/`.
  - **توقيع الـAPK**: أول بناء في CI خرج موقّعاً بمفتاح **مولَّد حديثاً** (AGP لم يجد
    `~/.android/debug.keystore` المُستعاد فأنشأ واحداً جديداً) — لكان رفض أندرويد تركيبه
    فوق التطبيق المثبّت. الحل: `android/app/build.gradle.kts` يقرأ `android/key.properties`
    (متجاهَل في git) لتعريف `signingConfigs.release` صراحةً، ويعود لمفتاح debug عند غيابه
    (فلا يتغيّر البناء المحلي)، و`android.yml` يكتب الملف من السرّ ثم **يتحقّق** من بصمة
    شهادة الـAPK الناتج ويفشل إن اختلفت. وأُصلح مسار أصول الإصدار (خطوات `run` تعمل من `app/`).
  - **الإصدار `v2.6.4`** (2026-12-14): `uni-v2.6.4-arm64.apk` (23,914,057 بايت،
    sha256 `bcd0b1f0…`)، versionCode **2064**، بصمة الشهادة
    `5C:45:AF:42:…:F3` = نفس مفتاح debug القديم (متوافق للترقية فوق المثبّت).
  - **التحقّق**: CORS لـSupabase يعيد `*` لكل من `/auth/v1` و`/rest/v1` (مع preflight)
    فتعمل نسخة Pages. أُعيد نشر نسخة الخادم الاحتياطية بـ`./tool/fetch_web.sh` (منفذة من أحدث
    تشغيل `web.yml`) وأُرسل بريد استرجاع تجريبي إلى `muhasalahms+kamsatest@gmail.com`.
  - **ملاحظة**: `tool/release.sh` ما زال يبني محلياً على السيرفر (خطر OOM)؛ الإصدارات
    القادمة تُنشأ بـ`gh workflow run android.yml -f version=X.Y.Z` بدل تشغيله.

- **بناء الويب أخفّ عبر GitHub Actions (2026-12-14)**: `.github/workflows/web.yml` جديد يبني
  حزمتَي الويب (الجامعة `web_main.dart` + لوحة `admin_main.dart`) على عدّاء GitHub مع
  `--no-wasm-dry-run` لتخطّي تمريرة wasm، ويرفع أثرَين `kamsa-web`/`kamsa-admin`. سكربت الخادم
  `app/tool/fetch_web.sh` ينزّل آخر تشغيل ناجح (`gh run download`) وينشره في `/srv/www/kamsa-web`
  و`/srv/www/kamsa-admin` عبر `rsync` مع الحفاظ على `robots.txt` و`.last_build_id`. **الخادم لم
  يعد يبني الويب** (سكربتا `build_web.sh`/`build_admin.sh` يبقيان بديلاً محلياً).
  - الاستخدام: `gh workflow run web.yml` ثم `cd app && ./tool/fetch_web.sh [run-id] [--no-deploy]`.
- **إصلاح البَدَل التلقائي (auto-subs) في تطبيق الجامعة (2026-12-14)**:
  `supabase/migrations/0066_uni_autosub.sql` (**مطبّق حيّاً**، نسخة `0066`).
  - **السبب الجذري**: الخادم كان يحسب البَدَل صحيحاً داخل `uni_score_squad`، لكن شاشة
    النقاط (`points_tab.dart`) كانت تجمع نقاط الأساسيين محلياً وتتجاهل البدلاء، فتُهدَر نقاط
    كل بديل دخل. الخلل في **العرض** لا في المحرّك.
  - المحرّك صار دالة مستقلة `public.uni_autosubs(p_gw,p_squad)`: تُرجع أزواج (خارج/داخل)
    **فقط** بعد أن تنتهي كل مباريات الجولة (`played/postponed/cancelled`، والجولة بلا
    مباريات تُعدّ منتهية)؛ تستبعد أساسياً لعب 0 دقيقة **وحصل على بطاقة**؛ تراعي `sub_order`
    وGK↔GK والحد الأدنى للتشكيلة (3-5 DEF/2-5 MID/1-3 FWD)؛ كل بديل يدخل مرة واحدة؛
    والكابتن→الوصيف عند غياب الكابتن.
  - جدول جديد `public.uni_squad_subs` يخزّن الأزواج (RLS كالتشكيلة)، و`uni_calculate_gameweek`
    يكتبه (idempotent، يصحّح عند إعادة التشغيل).
  - RPC قراءة جديد `public.uni_squad_gameweek(p_squad,p_gw)`: التشكيلة الفعّالة بعد البدل +
    أعلام `sub_in/sub_out` + الكابتن الفعّال + مجموع الجولة + الخصومات.
  - التطبيق: `points_tab.dart` يقرأ المجموع والتشكيلة من الخادم؛ `uni_pitch.dart` يرسم سهم
    أخضر (دخل) وأحمر (خرج) في وضع النقاط؛ `models.dart`/`providers.dart` أضيفا `subIn/subOut`
    و`UniGwResult` + `uniSquadGameweekProvider`.
  - **الفحوص**: pgTAP `supabase/tests/uni_autosub_test.sql` (**20/20**: البوّابة، 3 غيابات،
    حارس الحارس، حد التشكيلة، البطاقة، كابتن غائب→وصيف، دكة لم تلعب، read model،
    التخزين/idempotency). Flutter: اختبار أعلام البدل في `uni_models_test.dart`؛
    `flutter analyze` نظيف و**192 Flutter** خضراء.
  - **لا تغيير في نتائج GW1**: إعادة حساب `uni_score_squad` على الجولة 1 أعطت **0 فروق** عن
    المخزّن (93 تشكيلة). لذا لا يحتاج أي مدير تصحيح نقاط من هذا الـmigration.
- **إصلاح حارس التشكيلة + إعادة حساب GW1 (2026-12-14)**: `supabase/migrations/0067_uni_autosub_formation_fix.sql`
  (**مطبّق حيّاً**، نسخة `0067`). كان `uni_autosub_legal_picks` يحسب التشكيلة الناتجة بأن
  يحذف الأساسيين المُبدَّلين والخارج لكنه **لا يعيد البدلاء الذين دخلوا سابقاً**، فيرى DEF=2 بعد
  تبديل DEF→DEF ويحجب التبديل التالي المشروع. الآن يستقبل `p_used` (الداخلون) ويضمّهم للحساب؛
  و`uni_autosubs` يمرّر `v_used`. **خادمي فقط، بلا إعادة بناء التطبيق.**
  - أُعيد حساب GW1 (93 تشكيلة): **5 فرق تغيّرت، +5 بدلات (116→121)، +16 نقطة (2973→2989)**:
    Tarig +2، الصقور🦅 +2، المريخ +7، عوارض السنتر +3، فريق الثلاثين +2. `uni_squad_picks`
    لم تُلمس (1395 صفاً)، وإعادة الحساب idempotent (121 بلا تكرار).
  - **الفحوص**: pgTAP `uni_autosub_test.sql` **22/22** (اختباران جديدان: الحارس يعدّ بديلاً دخل
    سابقاً فيسمح بالتبديل التالي؛ وبدونه يُحجب). Flutter **192** خضراء و`flutter analyze` نظيف.
- **إشعار «تحديث متوفر» + تعميم v2.6.3 (2026-12-14)**: `supabase/migrations/0065_uni_update_notify.sql`
  (**مطبّق حيّاً**، نسخة `0065`).
  - نوع إشعار جديد `update` + عمود تفضيل `update boolean default true` + تحديث قائمة
    `uni_set_notification_pref`. RPC جديد للمشرف فقط
    `public.uni_admin_announce_update(p_version, p_note default null)`: يُنشئ صفّاً واحداً
    لكل مالك تشكيلة (idempotent عبر مفتاح `update:<version>`)، بعنوان
    `Update <version> available` ومسار `/update`، ويعيد عدد الصفوف المُنشأة. التسليم عبر
    فحص `uni-notify-scan` نفسه (يظهر في الصندوق ويحترم المفتاح).
  - التطبيق: `update` في `kUniNotificationKinds` + تسمية/لون/أيقونة في `notifications_screen.dart`
    + نص `App updates` عربي/إنجليزي.
  - **أُرسل التعميم فعلياً**: `uni_admin_announce_update('2.6.3')` أنشأ **97 صفّاً** (كل مالك
    تشكيلة)، ثم فحص الدفع سلّمها: **83 أُرسل**، 0 مكتوم (14 بلا رمز جهاز لكن الصف يبقى في
    الصندوق). لا إشعار «تحديث» سابق في 0065.
  - **الفحوص**: pgTAP `supabase/tests/uni_update_notify_test.sql` (**13/13**: منع المدير
    العادي، رفض النسخة الفارغة، صفّ لكل مدير، idempotency، نص مخصّص، التفضيل). Flutter:
    حالة `update` في `uni_notifications_test.dart`. المجموع الحيّ **272 pgTAP** و**191 Flutter**.
- **إصدار v2.6.3 (2026-12-14)**: بُني APK الإصدار (`./tool/build_apk.sh full 2.6.3`، arm64،
  23.9MB، versionCode `2063` / versionName `2.6.3`) ونُشر على GitHub
  (`https://github.com/Mohammed262626/Fantasy-KL/releases/tag/v2.6.3`) بالملفّين
  `uni-v2.6.3-arm64.apk` + `.sha256`
  (`aacb429b6262b5d21e1d46787b5a416bc2f44a442ba9ed5ebcd0534486e94483`). هذا أول إصدار يحمل
  الورشات الست + التخزين المؤقت/الترقيم + تغيير الأسعار + أيقونة الإشعار (كلّها بعد وسم
  v2.6.2 الذي كان بناءً فقط). **لم يُطبَّق أي تغيير سعر حيّ ولم يُرسَل أي بثّ.**
- **تغيير أسعار جماعي + إشعار «تغيّر السعر» (2026-12-14)**: `supabase/migrations/0064_uni_price_change.sql`
  (**مطبّق حيّاً**، نسخة `0064`).
  - نوع إشعار جديد `price_change` (تحديث `uni_notifications_kind_check`) + عمود
    `price_change boolean default true` في `uni_notification_prefs` + تحديث قائمة
    `uni_set_notification_pref` المسموحة. `push-send` يقرأ التفضيلات بالأعمدة تلقائياً فلا
    يحتاج تعديلاً.
  - RPC جديد `public.uni_admin_apply_price_change(p_percent numeric)` (للمشرف فقط): يرفض ما
    خارج **5–20%**، يرفع سعر كل لاعب **نشط** بالنسبة المختارة، **يقصّ عند سقف 15.0**،
    ويسجّل الفرق في `price_change` (يظهر في الملعب)، ثم يُشعر كل مالك تشكيلة **مرة واحدة**
    عبر `app.uni_notify_managers('price_change', …)` (مفتاح دفعة فريد). يُعيد عدد اللاعبين
    المتأثّرين. **لا يغيّر الأسعار تلقائياً** — القرار في يد المشرف من الواجهة.
  - التطبيق: زر **Price change** في Admin › Teams & players يفتح ورقة فيها شريط تمرير
    **5–20%** + تأكيد قبل التنفيذ (`admin_players_tab.dart`). أيقونة/لون/تسمية النوع الجديد
    في `models.dart` + `notifications_screen.dart`، ونصوص عربية في `app_strings.dart`.
  - **أيقونة الإشعار صارت شعار التطبيق**: أُضيف `@drawable/ic_notification` (نسخة بيضاء
    أحادية من شعار KaMSA بكل الكثافات mdpi…xxxhdpi) + `com.google.firebase.messaging.default_notification_icon`
    في `AndroidManifest.xml`، وصارت الإشعارات المحلية (`core/notifications.dart`) تستخدم
    الأيقونة الجديدة بدل `@mipmap/ic_launcher`.
  - **الفحوص**: pgTAP `supabase/tests/uni_price_change_test.sql` (**15/15**: منع المدير
    العادي، رفض ما خارج 5–20%، الحساب الدقيق، القص عند 15.0، إشعار واحد لكل مالك، تفضيل
    النوع الجديد). Flutter `app/test/uni_price_change_test.dart` (3/3). المجموع الحيّ
    **259 pgTAP** و**190 Flutter**، و`flutter analyze` نظيف.

- **جولة المتابعة — ذاكرة قراءة داخل Postgres + ترقيم الصفحات (2026-12-14)**: لا يوجد Redis
  في هذه البيئة (لا حاوية، لا ثنائي، ولا امتداد Redis لـ Postgres)، فالذاكرة نُفّذت داخل
  Postgres نفسه بدل خدمة جديدة.
  - `supabase/migrations/0062_uni_cache.sql` (**مطبّق حيّاً**، نسخة `0062`، نسخة احتياطية
    `backups/pre_0062_cache_20261214_102935.dump`): جدول `app.uni_cache(key,value,expires_at)`
    + `app.uni_cache_get/put/clear`. تُلفّ بها النماذج الثقيلة (cache-first + TTL 60ث):
    `uni_general_standings`, `uni_batch_standings`, `uni_gw_summary`, `uni_team_of_week`,
    `uni_squad_values`, `uni_best_leagues` (الجسم الأصلي أُعيدت تسميته `*_uncached` ومُنع
    الوصول إليه). triggers `uni_cache_bust` على الكتابة إلى `uni_squad_results`,
    `uni_squad_players`, `uni_transfers`, `uni_player_stats`, `uni_players`, `uni_gameweeks`
    تُفرغ الذاكرة فوراً (لا بيانات قديمة بعد أي كتابة). **أسماء/تواقيع RPC لم تتغيّر.**
  - `supabase/migrations/0063_uni_pagination.sql` (**مطبّق حيّاً**، نسخة `0063`): أُضيف
    `p_offset` بجانب `p_limit` إلى `uni_injury_news`, `uni_new_players`,
    `uni_top_player_by_gameweek`, `uni_gw_transfer_trends`, `uni_squad_values`,
    `uni_best_leagues` (القيمة الافتراضية 0 تُبقي كل نداء قديم صالحاً).
  - التطبيق: `uniListPageSize = 30` + `uniReportsPageProvider`/`uniManagersPageProvider`/
    `uniNotificationsPageProvider` (StateProvider، مستورد من `flutter_riverpod/legacy.dart`
    في Riverpod 3). زر **Load more** (`UniLoadMore` في `widgets.dart`) في: صندوق الإشعارات،
    Admin › Reports، Admin › Reports › Managers. عدّاد غير المقروء صار استعلاماً خادمياً
    (`uniUnreadCountProvider`) ليبقى الشعار صحيحاً عند تحميل صفحة واحدة.
  - **الفحوص**: pgTAP `supabase/tests/uni_cache_test.sql` (**11/11**؛ hit/miss، انتهاء TTL،
    إفراغ عند الكتابة، تطابق الملف المخزّن مع إعادة الحساب، عدم تداخل الصفحات). Flutter:
    `app/test/uni_pagination_test.dart` (2/2). المجموع الحيّ **244 pgTAP** و**187 Flutter**.

- **المرحلة 6 — نسيان كلمة المرور (إعادة تعيين من الإدارة، 2026-12-14)**: الخادم
  `supabase/migrations/0061_uni_password_reset.sql` (**مطبّق حيّاً**، نسخة `0061`، نسخة
  احتياطية `backups/pre_0061_password_reset_20261214_094836.dump`):
  - جدول `public.uni_password_resets` (user_id, created_by, created_at, used_at) + RLS
    (المدير يقرأ صفوفه فقط، والأدمن الكل؛ **بلا كتابة مباشرة**). فهرس فريد جزئي لصفّ
    معلّق واحد لكل مدير.
  - `app.generate_temp_password()` = كلمة مرور مؤقتة من 10 محارف (أبجدية بلا محارف
    متشابهة) عبر `extensions.gen_random_bytes`.
  - RPC `uni_admin_reset_password(p_user_id)` (security definer): **أدمن فقط**
    (`app.is_admin()`)، يرفض هدفاً أدمن (`cannot_reset_admin`)، مستخدماً مجهولاً
    (`user_not_found`)، يبطل أي إعادة تعيين معلّقة سابقة، يضبط
    `auth.users.encrypted_password = extensions.crypt(pw, gen_salt('bf',10))`، يسجّل صفّاً،
    ويكتب `app.audit('password.reset', …)`. يعيد كلمة المرور المؤقتة نصّاً صريحاً مرّة واحدة.
  - RPC `uni_password_reset_complete()`: المدير بعد تغيير كلمته يعلّم الصفّ مستعملاً +
    `app.audit('password.changed', …)`.
  - **الفحوص**: pgTAP `supabase/tests/uni_password_reset_test.sql` (**19/19 خضراء**: رفض
    غير الأدمن والمجهول، رفض إعادة تعيين حساب أدمن، تحقّق كلمة المرور المؤقتة عبر
    `crypt`، معلّق واحد فقط، RLS، إتمام التغيير، منع الكتابة المباشرة).
  - **التطبيق**: `_forgot()` في `auth_screen.dart` يوجّه المدير إلى واتساب الإدارة
    (`00249967827496`) بدل البريد (ورقة تأكيد + فتح `wa.me/249967827496`)؛ شاشة
    `/change-password` (`auth/change_password_screen.dart`) تُستدعى قسرياً عبر redirect في
    `router.dart` عند وجود إعادة تعيين معلّقة (فشل الفحص = لا حجب)؛ مزوّدات
    `uniPasswordResetPendingProvider` و`uniPasswordChangerProvider` و`uniManagersProvider`
    و`uniPasswordResetSenderProvider`؛ قسم الأدمن **Reports** صار فيه تبويب فرعي
    **Reports | Managers** (`admin/admin_reports_tab.dart` + `admin/admin_managers_tab.dart`)
    يعرض المدراء وزرّ إصدار كلمة مؤقتة + نسخها (نُقل داخل Reports بدل قسم سادس منفصل). ترجمات
    EN/AR. اختبار `app/test/uni_password_reset_test.dart` (**3/3**)، والمجموع **184 اختبار
    Flutter خضراء**، `flutter analyze` نظيف. **لا بناء APK/ويب.**
  - **ملاحظة جانبية**: أُضيف مفتاح `ValueKey('admin-sections')` لشريط أقسام الأدمن،
    وحُدّث مساعد `_openSection` في `uni_admin_test.dart` ليتمرّر بوعي RTL (يفيد عند
    تمرير الشريط). الأقسام بقيت خمسة.

- **المرحلة 5 — الإبلاغ عن مشكلة (2026-12-14)**: الخادم
  `supabase/migrations/0060_uni_reports.sql` (**مطبّق حيّاً**، نسخة `0060`، نسخة احتياطية
  `backups/pre_0060_reports_20261214_094028.dump`):
  - RPC `uni_submit_report(subject, message, app_version, platform)` (security definer)
    يتحقق من المدخلات ويعيد `uuid`، ويربط تلقائياً `user_id` و`email` (من الحساب)
    والتاريخ. **حدّ تكرار**: 3 تقارير/ساعة + فاصل 30 ثانية (رسالتان منفصلتان).
  - الجدول `public.uni_reports` + RLS (إدخال كصاحب، قراءة للأدمن فقط) موجودة أصلاً من
    `0057`؛ أُضيف فقط `grant execute` لـ authenticated.
  - **الإرسال عبر واتساب من الجهاز** لا من الخادم: بعد الحفظ يفتح التطبيق
    `wa.me/249967827496` برسالة مُعبّأة — **لا توكن بوت ولا مفتاح سرّي في التطبيق**
    (قرار المستخدم: إسقاط تيليجرام لصالح واتساب).
  - **الفحوص**: pgTAP `supabase/tests/uni_reports_test.sql` (**13/13 خضراء**: تحقق
    الرسالة القصيرة/الطويلة، الحدّ بالساعة، الفاصل، غياب الجلسة، RLS قراءة أدمن فقط).
  - **التطبيق**: ثابت `kUniAdminWhatsApp` + مساعد `uniWhatsAppUri` في `uni/contact.dart`؛
    مزوّدا `uniReportSenderProvider` و`uniUrlOpenerProvider` (قابلان للاستبدال في
    الاختبارات)؛ شاشة `/report` (`uni/more/report_problem.dart`) بنموذج قصير (موضوع
    اختياري + رسالة إلزامية) مع إرفاق النسخة/المنصة/الحساب؛ صفّ «Report a problem» في
    More؛ يظهر في Admin › Reports (موجود). ترجمات EN/AR. اختبار
    `app/test/uni_reports_test.dart` (**3/3**)، والمجموع **181 اختبار Flutter خضراء**،
    `flutter analyze` نظيف. **لا بناء APK/ويب.**

- **المرحلة 4 — الإشعارات (push + قائمة داخل التطبيق، 2026-12-14)**: الخادم
  `supabase/migrations/0059_uni_notifications.sql` (**مطبّق حيّاً**، نسخة `0059`):
  - جدول `public.uni_notifications` (user_id, kind ∈ news/message/goal/red_card/result,
    title, body, route, `dedupe_key`, created_at, read_at, pushed_at) + **فهرس فريد
    `(user_id, dedupe_key)`** = «بلا تكرار». RLS: كل مدير يقرأ صفّه فقط (والأدمن الكل).
  - جدول `public.uni_notification_prefs` (مفاتيح لكل نوع) + RPC
    `uni_set_notification_pref(kind, enabled)` وقراءة ذاتية عبر RLS.
  - **المولّدات (triggers على الجداول الحقيقية)**: منشور جديد → كل المدراء (`news`)؛
    هدف/بطاقة حمراء (أو صفراء ثانية) في التايم لاين → مالكو اللاعب في تلك الجولة
    (`goal`/`red_card`)، وحذف الحدث **يسحب** الإشعار؛ إغلاق الجولة (`is_finished`) →
    نتيجة كل فريق (`result`)؛ RPC أدمن `uni_admin_broadcast` → `message`.
  - RPC قراءة: `uni_mark_notifications_read(uuid[])` و`uni_mark_all_notifications_read()`.
  - **الدفع (push)**: توسيع `push-send` بنوع `uni-notify-scan` يقرأ الصفوف غير المُرسَلة
    (`pushed_at is null`)، يحترم مفاتيح النوع، يرسل FCM ويثبّت `pushed_at` (idempotent).
    أُضيف نداء ثالث في `supabase/deadline-tick.sh` (مؤقّت systemd كل 5 دقائق).
    **لا مفاتيح سرّية في التطبيق.**
  - **الفحوص**: pgTAP `supabase/tests/uni_notifications_test.sql` (**18/18 خضراء**:
    المولّدات، التكرار، السحب عند الحذف، RLS، القراءة، المفاتيح، صلاحية البثّ)؛
    deno 22 اختبار خضراء؛ `deno check` نظيف؛ `flutter analyze` نظيف.
  - **التطبيق**: موديل `UniNotification` + `kUniNotificationKinds`؛ مزوّدات
    `uniNotificationsProvider`/`uniUnreadCountProvider`/`uniNotificationPrefsProvider`؛
    شاشة `/notifications` (قائمة + شارة غير مقروء + «تعليم الكل كمقروء» + ورقة مفاتيح
    لكل نوع)؛ شارة عدّاد غير المقروء على تبويب Feed في الشريط السفلي وجرس في رأس Feed؛
    ترجمات EN/AR. اختبار `app/test/uni_notifications_test.dart` (**3/3**)، والمجموع
    **178 اختبار Flutter خضراء**. **لا بناء APK/ويب.**

- **المرحلة 3 — مشاهدة فرق المدراء الآخرين (قراءة فقط، 2026-12-14)**: المُعظم كان
  موجوداً (`RivalTeamScreen` + `uniSquadWeeksProvider`/`uniRivalSquadProvider`، يُفتح
  من ترتيب «General/My Batch» ومن جدول أي دوري)، فأُغلقت الفجوات.
  - **حماية الموعد من الخادم**: مثبّتة أصلاً في `uni_squad_lineup` (شرط
    `g.deadline <= now()`) وفي سياسة RLS على `uni_squad_picks`. أُضيف اختبار pgTAP
    `supabase/tests/uni_rival_test.sql` (**7/7 خضراء**): الجولة المنتهية تُظهر التشكيلة
    كاملة، والجولة المفتوحة تُخفيها حتى عن صاحبها (RPC + الجدول)، والمدير يرى نافذته
    المفتوحة، والخِصم يرى المنتهية فقط.
  - **الترتيب**: يُمرّر `rank` كـ query param من `leagues_screen` و`league_detail_screen`
    عبر الراوتر إلى `RivalTeamScreen`، ويظهر «Rank #N» في بطاقة الملخّص.
  - **النقر على لاعب**: أرضية الخصم أصبحت تفاعلية (`UniPitch.onTap`) وتفتح ورقة
    **للقراءة فقط** (نمط `points_tab` المستعاد) تعرض دقائق/أهداف/صناعة/شباك نظيفة/
    بطاقات + الإجمالي (×2 للقائد) + سطر حالة اللاعب من المرحلة 2، مع زر «Close» فقط —
    لا تعديل.
  - **الفحوص**: `flutter analyze` نظيف، **175 اختبار Flutter خضراء** (منها
    `uni_rival_test.dart` الجديد: الأرضية/سطر السبب، ترتيب `#N`، فتح ورقة التفصيل)،
    و7 pgTAP خضراء. **لا بناء APK/ويب.**
  - **ملاحظة**: «الشرائح (chips)» غير موجودة في لعبة الجامعة أصلاً — لا شيء لبنائه.

- **المرحلة 2 — حالة اللاعب: شك/إصابة/إيقاف/غير متاح + سبب + جولة العودة
  (2026-12-14، `0058` مطبّق حيّاً)**: توسيع ما بدأته `0048`.
  - **النسخة الاحتياطية**: `backups/pre_0058_availability_20261214_084643.dump` (1.0M).
  - **الخادم (`supabase/migrations/0058_uni_player_availability.sql`)**:
    - توسيع قيد `uni_players.status` إلى
      `available | doubtful | injured | suspended | unavailable`، وإضافة عمودَي
      `status_note` (السبب) و`return_gameweek` (int، `> 0` أو null).
    - دالتان خالصتان مشتركتان: `uni_player_status_code(text)` (`S/I/D/OUT/OK`) و
      `uni_player_status_rank(text)` (ترتيب الشدّة) — تطابقان منطق التطبيق.
    - إعادة كتابة `uni_injury_news` لتُظهر `status_note` و`return_gameweek`، وترتيب
      الشدّة عبر `uni_player_status_rank` (اضطرّرت لـ`drop function` لأن نوع الإرجاع تغيّر).
  - **الاختبار `supabase/tests/uni_player_availability_test.sql` (20/20 خضراء)**: قبول
    الحالات الأربع، رفض حالة مجهولة (`23514`)، رفض `return_gameweek = 0`، تخزين السبب
    والعودة، مطابقة أكواد/رتب الدوال، ظهور سبب+جولة العودة في `uni_injury_news` وترتيبها
    من الأشدّ، وإخفاء المتاح بلا ملاحظة، وقراءة الدوال/التغذية لأي مستخدم مسجّل.
  - **التطبيق**:
    - `models.dart`: `UniPlayer` صار له `statusNote`, `returnGameweek`, و`isInjured`
      /`isSuspended`/`hasFlag`/`statusCode`/`availabilityReason` (ملاحظة ← خبر + «GWn»)،
      و`UniNewsItem` صار يحمل السبب وجولة العودة.
    - `widgets.dart`: مفردات مشتركة `uniAvailabilityStatuses` + `uniStatusCode`
      /`uniStatusColor`/`uniStatusIcon`/`uniStatusLabel` وواجهتا `UniStatusBadge`
      (رمز على القميص) و`UniAvailabilityLine` (أيقونة + سبب + جولة العودة).
    - العرض في: شارة القميص + سطر السبب على أرضية `uni_pitch` (تسري نفسها على فرق
      الخصوم)، وورقة اللاعب (`my_team_tab`) و`points_tab`، وبطاقة «أخبار الإصابات»
      وشارة القميص في `status_tab`، وسوق الانتقالات (`replacement_screen`، تحذير بلا
      حجب)، وقائمة «Teams & players» في لوحة الإدارة.
    - **الإدارة (`admin_players_tab`)**: قائمة الحالة الخمس حالات + حقل «السبب» + حقل
      «جولة العودة» (يظهر عند حالة غير متاح)، ويُحفظ كل ذلك مع اللاعب.
    - **البطاقة الحمراء**: `match_editor_screen` — بعد تسجيل حدث `red` يظهر نُصح
      «إيقاف اللاعب للجولة القادمة؟» (تعيينه موقوفاً عبر `uni_players`)؛ **تحذير فقط
      ولا يمنع الحفظ أو النشر أبداً**، وأي فشل في النُصح يُبتلع.
    - مفاتيح EN/AR جديدة (Injured/Suspended/Back for GW/Reason/Return gameweek/…).
  - **الفحوص**: `flutter analyze` نظيف، **172 اختبار Flutter خضراء** (منها
    `uni_availability_test.dart` الجديد)، و20 pgTAP خضراء. **لا بناء APK/ويب.**

- **المرحلة 1 — إعادة تنظيم لوحة إدارة الجامعة + سير عمل المباراة + سجل تدقيق
  (2026-12-14، `0057` مطبّق حيّاً)**: أُنجز تدقيق كامل للوضع مقابل النموذج الفعلي
  وخطة من 7 مراحل، ثم نُفّذت المرحلة 1.
  - **النسخة الاحتياطية**: `backups/pre_admin_refactor_20261214_082652.dump` (986K).
  - **الخادم (`supabase/migrations/0057_uni_match_admin_refactor.sql`)**:
    - `uni_match_stage(fixture)` — مرحلة مشتقّة: `scheduled` → `lineups` → `live`
      (`first/half/second`) → `review` (`full`) → `published`، لا عمود مخزّن (لا انحراف).
    - عرض `uni_match_overview` (fixture + GW + مرحلة) للقراءة من PostgREST.
    - جدول `app.admin_audit` (+ عرض `public.uni_admin_audit` بـ`security_invoker`، لأن
      PostgREST يكشف `public` فقط) + `app.audit(...)` + trigger `audit_match_event` و
      `audit_match_state` (يسجّلان `auth.uid()`)، ونداء صريح في RPC التشكيلة.
    - تشديد `uni_match_validate_event` (البديل يجب أن يكون **من البدلاء** →
      `sub_in_not_on_bench`) وتشديد `uni_match_admin_publish` (الفريقان بـ11 أساسي
      **و1 حارس بالضبط** → `incomplete_lineups`)، وإعادة كتابة `uni_match_admin_setup`
      مع تدقيق. (كان هناك خطأ كامن `p_captain = v_id` يُنتج NULL عند غياب القائد →
      صار `p_captain is not null and p_captain = v_id`.)
    - **جدول `uni_reports`** (هدف قسم Reports): `user_id/email/subject/message/app_version/
      platform/status/admin_note/...`، RLS: الإدخال للمستخدم لنفسه، والقراءة/التحديث/الحذف
      للأدمن (`app.is_admin()`).
  - **اختبار pgTAP جديد `supabase/tests/uni_match_admin_test.sql` (17/17 خضراء)**: المراحل
    الخمس، رفض النشر بتشكيلة واحدة (`no_lineups`)، منع رجوع أساسي كبديل
    (`sub_in_not_on_bench`)، وجود صفوف تدقيق، ورفض كل عمليات الأدمن لغير الأدمن
    (`not_admin`) مع حجب سجل التدقيق.
  - **الواجهة داخل التطبيق (`app/lib/uni/admin/`)**: الأقسام صارت خمسة بالترتيب
    **Gameweeks · Teams & players · Matches · News · Reports** (`admin_screen.dart`).
    `Matches` قسم جديد (`admin_matches_tab.dart`) يضم تبويبَي **Fixtures** (محرّر
    المباريات) و**Stats** (الإدخال اليدوي النادر). أُضيفت شارة **Stage** على بطاقات
    المباريات (من `uniMatchStagesProvider`) بجانب حالة المباراة. قسم **Reports** جديد
    (`admin_reports_tab.dart`) يعرض البلاغات (فتح/حل/حذف). `News` = نفس تبويب Feed.
    مزوّدات جديدة في `providers.dart`: `uniMatchStagesProvider`, `uniReportsProvider`,
    `uniMatchAuditProvider`. مفاتيح EN/AR جديدة في `app_strings.dart`.
  - **الفحوص**: `flutter analyze` نظيف، **163 اختبار Flutter خضراء** (حُدّث
    `app/test/uni_admin_test.dart` للأقسام الخمسة)، و17 pgTAP خضراء. **لا بناء APK/ويب.**

- **إصدار v2.6.2 (2026-12-14) — إصلاح توافق التثبيت**: شكوى المستخدم أن التطبيق
  يعطي «حزمة غير صالحة» عند التثبيت على Redmi Pad Pro (آخر إصدار). فُحص المنشور
  `uni-v2.6.1-arm64.apk` بعمق: بصمة sha256 مطابقة للبناء المحلي، توقيع v2 صحيح
  (`apksigner verify` = Verifies)، `zipalign -c -p 4` ناجح، سلامة الـzip سليمة،
  versionCode 2061، arm64-v8a، minSdk 24 / targetSdk 36، وبلا وسم `split` (حزمة
  مستقلة). و`2.5.2` مطابقة تماماً لـ`2.6.1` في كل البيانات الوصفية عدا رقم الإصدار،
  ونفس شهادة التوقيع (Debug `5c45af42…`). أي أن ملف الـAPK سليم وليس سبب المشكلة،
  والسبب على جهة الجهاز (تعارض تثبيت سابق بتوقيع مختلف، أو حماية Play Protect، أو
  تنزيل مبتور). التحسين المطبّق: `app/android/app/build.gradle.kts` يفعّل الآن
  **v2 + v3** للتوقيع (كان v2 فقط) لتحسين توافق مثبّتات OEM (MIUI/HyperOS)؛
  أبقى AGP توقيع v1 مُعطّلاً لأن minSdk 24 (لا يلزم على Android 7+). بُني
  `./tool/build_apk.sh full 2.6.2` → `versionCode 2062`/`versionName 2.6.2`،
  sha256 `98e454cc…`، ونُشر على GitHub (Latest، بلا إشعارات push). نصيحة للمستخدم:
  إزالة تثبيت النسخة القديمة أولاً ثم التثبيت.

- **إصلاح عاجل: «تغيير القائد لا يعمل» — وكل الكتابات في تطبيق الجامعة (2026-12-14، `0056`
  مطبّق حيّاً)**: العَرَض الذي أبلغ عنه المستخدم: تغيير القائد (وأيضاً حفظ التشكيلة، الانتقالات،
  وزر «احتساب الجولة» في لوحة الإدارة) يفشل عبر التطبيق الحقيقي. **السبب الجذري**: كل هذه
  المسارات تنادي `uni_assert_editable()` → `uni_advance_gameweeks()`، وهذه الدالة كانت تنفّذ
  جملتي UPDATE **بلا WHERE**:
  `update uni_gameweeks set is_current = (id = v_new_id);` و
  `update uni_squads set free_transfers = least(5, free_transfers + 1);`.
  PostgREST يتصل بدور `authenticator` الذي يُحمِّل مكتبة **`safeupdate`** (من `pg_roles.rolconfig`:
  `supautils, safeupdate`)، وهي ترفض أي UPDATE/DELETE بلا WHERE — حتى داخل دالة SECURITY DEFINER.
  فتظهر `21000 "UPDATE requires a WHERE clause"` قبل أن تُنفَّذ أي كتابة. القراءات سليمة، ولهذا
  بدا التطبيق حيّاً. لم يُكتشف سابقاً لأن `psql` (superuser) لا يُحمِّل `safeupdate`، فالعطل يظهر
  عبر HTTP فقط. **الإصلاح** (`supabase/migrations/0056_uni_advance_gameweeks_safeupdate.sql`):
  إعادة إنشاء الدالة بجملتي WHERE حقيقيتين ومُحافظتين على نفس النتيجة النهائية:
  `where is_current is distinct from (id = v_new_id)` و`where free_transfers < 5`.
  مسحٌ لكل دوال `public`/`app` (وكل المخططات غير النظامية) أكّد أن `uni_advance_gameweeks`
  **هي الوحيدة** ذات DML بلا WHERE، فالـmigration الواحد يغلق المشكلة كلها. لا يحتاج بناء تطبيق
  (خادمي). **تحقّق حيّ عبر HTTP**: `uni_advance_gameweeks` و`uni_set_lineup` صارا 204، وتغيير قائد
  فعلي (swap ثم استرجاع الأصل) ثبَت في القاعدة، والتحقق ما زال يعمل (`captain_not_starting`)،
  ورصيد الانتقالات لم يتغيّر (1..4، 96 فريقاً)، وGW2 ما زال الحالي. محرّر مباريات الأدمن غير
  متأثّر (يستعمل `app.is_admin()` لا `uni_assert_editable`). نسخة احتياطية:
  `backups/pre_0056_20261214_063725.dump`.

- **إصدار v2.6.0 (2026-12-14)**: نُشر على GitHub (و`latest-release` تُرجِع `2.6.0`) مع
  `uni-v2.6.0-arm64.apk` (23,666,407 بايت، بصمة `886ab83d…`) و`.sha256`. أُرسل إشعاران
  («تحديث جديد قريباً» ثم «تحديث متوفر» لمسار `/update`): **95 جهازاً، 0 فشل** (بعد `0055`
  يعمل أيضاً مسار جلسة الأدمن). **عطلان في أدوات الإصدار اكتُشفا وأُصلحا**:
  1. `build_apk.sh` لم يكن يمرّر `-t lib/uni_main.dart`، فبنى التطبيق القديم `lib/main.dart`
     بلا ضبط إصدار (بقي `pubspec` = `1.9.0+24`): خرج أول APK بـ`versionCode 2024`
     و`versionName 1.9.0`، أي **أقدم** من المثبّت `2.5.2` (2052) → رفضه أندرويد
     («حزمة غير صالحة»)، وكان التطبيق الخطأ أيضاً.
  2. `flutter build` أعاد استخدام kernel قديم (`app.dill` لم يُحدَّث) فظل الـAPK مطابقاً لبناء
     سابق بالبصمة نفسها — الحل عند الشك: `flutter clean` + حذف `.dart_tool/flutter_build`.
  الإصلاح (`9a73a1b`): السكربت يبني `uni_main.dart` دائماً ويأخذ الإصدار كوسيط ثانٍ
  (`X.Y.Z` → رمز `X*1000+Y*10+Z`؛ ولأن arm64-v8a يضيف Flutter `+2000` يُمرَّر الباقي)،
  و`release.sh` يمرّر وسم الإصدار. الحزمة المُصحّحة: `versionCode 2060`/`versionName 2.6.0`،
  موقّعة v2، وتحوي نصوص `ab45acd` — تحقّق بالتنزيل ومطابقة البصمة والتوقيع.

- **إصدار v2.6.1 (2026-12-14)**: لأن 2.6.0 خرج معطوباً (أعلاه)، أُعيد البناء والنشر كـ`v2.6.1`
  (`./tool/build_apk.sh full 2.6.1` → `versionCode 2061`/`versionName 2.6.1`، 23,666,407 بايت،
  بصمة `2ddf868b…`) مع `.sha256`، ودُفع `main` إلى `origin` (`313c71e`). `latest-release`
  تُرجِع `2.6.1`، والتنزيل العلني تحقّق (بصمة + توقيع + `aapt2`). **بناء نسخة الويب أُوقف
  بطلب المستخدم**: كان `dart2js` يستهلك الذاكرة (متاح 1063MB أثناءه) ويسبّب إعادة تشغيل
  السيرفر؛ `/srv/www/kamsa-web` ما زال على نسخة 12-12. وأُرسل إشعار «2.6.1 متوفر» عبر جلسة
  الأدمن: **94 جهازاً، 0 فشل، 1 رمز محذوف** (المسار `/update`).

- **صلاحيات `service_role` على مخطط `app` (2026-12-14، `0055` مطبّق حيّاً)**: views
  الجسر في `public` مُنشأة بـ`security_invoker = true`، فيُطبَّق امتياز المستدعي على جداول
  `app` — ولم يكن لـ`service_role` أي امتياز هناك، فكل قراءة من دالتَي الخادم عبر الجسر
  تفشل بـ`42501`. الأثر: فحص الأدمن في `push-send` و`publish-gameweek`
  (`db.from("profiles")`) يعيد `admin_only`، فتسقط **أزرار الإشعارات في لوحة الإدارة**
  (تحديث التطبيق ونتائج الجامعة) بصمت، و**نشر جولة الدوري الأصلي** عبر `publish-gameweek`
  معطّل (لا يستطيع قراءة `player_gameweek_stats`/`fixtures`/`players`). الإصلاح:
  `grant usage` + `grant select on all tables in schema app` + default privileges
  لـ`service_role` (المفتاح لا يغادر الخادم). **تحقّق حيّ**: كل views كانت 403 صارت 200،
  ومسار الأدمن في `push-send` صار يتجاوز الفحص (`400 title_required` بدل `403
  admin_only`). ملاحظة: إشعارات التحديث/النتائج تُرسل حالياً عبر ترويسة `x-kamsa-secret`
  من `supabase/.env` (تعمل)، وصارت تعمل أيضاً بجلسة الأدمن بعد `0055`.


- **نتائج المباريات وإدارتها — تطبيق الجامعة (2026-12-13، 3 مراحل)**: أُضيفت طبقة
  «ماذا حدث في المباراة» فوق `uni_fixtures` (كانت النتيجة تُكتب يدوياً بلا تفاصيل).
  - **الخادم (`supabase/migrations/0049_uni_match_events.sql` + `0050_uni_match_setup_fixes.sql`
    — **مطبّقان حيّاً** بعد نسخة احتياطية `backups/pre_0049_20261213_222443.dump`، ومسجّلان
    في `supabase_migrations`، و`notify pgrst reload schema`): enum
    `uni_match_event_kind` (`goal, owngoal, yellow, yellow2, red, sub, penmiss, pensave,
    save, mom`)، جداول `uni_match_state` (phase/clock/publish lock)، `uni_match_lineups`
    (أساسي/بديل/slot/bench_order/قائد)، `uni_match_events` (بـ`client_event_id` فريد لكل
    مباراة لمنع التكرار على الشبكات الضعيفة، و`minute` عمود مولّد يقصّ كل شوط إلى 45)،
    وعمود `uni_fixtures.referee`. RLS: قراءة لكل `authenticated`، والكتابة عبر RPC فقط.
    `uni_match_recalc()` يشتق الدقائق/الأهداف/الصناعة/الكروت/الشباك النظيفة إلى
    `uni_player_stats` (upsert على `(gameweek,player)` بلا تكرار) ونتيجة المباراة (الهدف
    العكسي لصالح الخصم)، والنقاط تبقى في `uni_calculate_gameweek`. RPCs:
    `_setup`, `_phase`, `_add_event` (idempotent), `_edit_event`, `_delete_event`, `_undo`,
    `_publish` (يقفل + حالة `played`), `_reopen`. **اختبار دخاني حيّ كامل (داخل معاملة
    متراجعة) نجح**: تشكيلتان 11+3، مراحل first/half/second، هدف+صناعة، كرت أصفر، تبديل،
    هدف وطرد في الشوط الثاني → 1-1 و`live`، دقائق 45 للأساسيين المنتهين عند الدقيقة 45،
    و0 للبديل، و75 لللاعب المطرود في 75؛ الهدف والصناعة في `uni_player_stats` بلا تكرار؛
    النشر يقفل الكتابة (`match_published`)، ثم reopen + undo (4 أحداث بعد التراجع).
  - **إصلاحان بعد الاختبار الحيّ (`0050_uni_match_setup_fixes.sql`، مطبّق)**: (1)
    `_setup` كان يكتب `is_captain` = NULL عند عدم اختيار قائد فيخالف NOT NULL → صار
    `coalesce(..., false)`؛ (2) `_recalc` كان يكتب 0-0 ويحوّل الحالة بمجرد وجود تشكيلة
    فريق واحد، فتظهر مباراة لم تبدأ كأنها انتهت 0-0 → الآن لا تُكتب النتيجة إلا بوجود
    التشكيلتين، والأهداف تبقى NULL حتى انطلاق المباراة (`phase = setup`).
  - **ثلاثة إصلاحات سلامة بيانات (مطبّقة حيّاً، `0051`–`0054`)**: (1) لا تُكتب صفوف
    `uni_player_stats` لدقائق صفرية عند حفظ التشكيلة قبل الانطلاق (كانت تظهر في جداول
    إحصاء الجولة)؛ (2) **الشباك النظيفة تشترط 60 دقيقة** مثل قاعدة Admin > Stats (كانت
    تُمنح لبديل لم يلعب فيُحسب له 4/1)؛ (3) عند إعادة حفظ التشكيلة تُحذف صفوف إحصاء
    اللاعبين المستبعدين حتى لا تبقى دقائقهم/أهدافهم في الجولة، و**النشر يتطلب تشكيلة
    الفريقين** (كان يمكن قفل نتيجة بفريق واحد). كلها اختُبرت في معاملات متراجعة،
    والبيانات الحيّة سليمة.
  - **الواجهة (A/B/C)**: `fixtures_screen.dart` — أسهم الجولات + `Deadline` + نطاق
    التواريخ، ومباريات مجمّعة بأيام كاملة بعناوين، والقميصان بجوار كبسولة النتيجة.
    `match_sheet.dart` — ورقة عند الضغط: الفريقان يمين/يسار، كل فئة بنقاط موقّعة
    (`+3`, `−1`)، الفئات غير المستخدمة مخفية (لا تصديات/بونص/دفاع)، وزر Match Details.
    `match_details_screen.dart` على `/match/:id` — رأس بالنتيجة وHT والهدّافين، و3 تبويبات:
    Facts (خط زمني للأحداث + بطاقة التاريخ/الملعب/الحكم)، Line-ups (ملعب بالتشكيلتين +
    أيقونات الأحداث + شارة القائد `C` + البدلاء)، Stats (مقارنة الفريقين من الأحداث).
  - **محرر المباراة (D)** `match_editor_screen.dart` على `/match/:id/edit` (من تبويب
    Fixtures في لوحة الإدارة): تهيئة 11 أساسي + بدلاء + خطة + قائد، أزرار المراحل الأربعة
    كل واحد يحفظ دقيقة قابلة للتعديل، خط زمني عمودي (جهة لكل فريق، الأحدث أعلى)، زر
    «+ إضافة حدث» كبير بمسار نوع→فريق→لاعبين صالحين فقط (هدف بصناعة اختيارية، تبديل
    خارج/داخل)، تعديل/حذف بتأكيد + تراجع، نشر يقفل النتيجة وإعادة فتح. أخطاء الـRPC
    تُترجم عبر `matchErrorText` إلى رسائل مفهومة.
  - **التحقق**: `flutter analyze` نظيف و**كل اختبارات Flutter تمر (162)**. أُضيف اعتماد
    `uuid` لتوليد معرّفات الأحداث. النصوص EN/AR كاملة في `app_strings.dart`.
  - **لم يُنشَر شيء بعد** (بحسب الاتفاق). Commits: `f75856f` (الخادم + طبقة البيانات)،
    `8784572` (الواجهات). **البيانات الحيّة لم تُمسّ**: جداول المباريات فارغة،
    و`uni_fixtures` كما هو (سوى مباراتي GW1)، و`uni_player_stats` بلا صفوف GW2/GW3.

- **قسم «الحالة» داخل صفحة «المزيد» — تطبيق الجامعة (2026-12-13)**: أُضيف قسم Status
  داخل شاشة More نفسها (لا صفحة جديدة) بتبويب مقطعي بنفس نمط تبويب الرئيسية
  (**Status** افتراضياً / **More** = محتوى المزيد كما هو)، مع عنوان + `Gameweek N` +
  زر تحديث على تبويب Status.
  - **الخادم (migration `0048_uni_status.sql`، مطبّق حيّاً)**: عمودا `status`
    (`available|doubtful|unavailable`) و`news` في `uni_players`، و11 دالة مُحصّية:
    `uni_manager_status`, `uni_gw_transfer_trends`, `uni_gw_hub`, `uni_gw_transfers_made`,
    `uni_squad_values`, `uni_best_leagues`, `uni_team_of_week`, `uni_top_player_by_gameweek`,
    `uni_gameweek_days`, `uni_injury_news`, `uni_new_players`. الصلاحيات: مُنعت عن
    `public` ومُنحت لـ`authenticated`. أُصلحت 3 مشاكل أثناء التطبيق: `position` كلمة محجوزة
    → عمود الإخراج `pos`؛ التباس أسماء CTE مع أعمدة الإخراج (`overall_points`/`gw_points`)
    → أُعيدت تسميتها `o_pts`/`g_pts`؛ و`uni_best_leagues` كان يستثني الدوري العام
    (`is_private=false` بلا صفوف `uni_league_members`) → صار يعتبره شامل كل الفرق.
  - **الواجهة**: `app/lib/uni/more/status_tab.dart` (جديد) — 11 بطاقة بترتيب الطلب
    (النقاط/الترتيب، الانتقالات/المالية، حالة الجولة، ملخّص الجولة + زر Team of the Week،
    أكثر انتقالات دخولاً/خروجاً، أفضل لاعبين حسب الجولة بتمرير أفقي + عنصر «الجولة
    القادمة» النائب، أغلى الفرق، أفضل الدوريات، أخبار الإصابات + Load more، اللاعبون
    المضافون). كل بطاقة بحالات تحميل/فراغ/خطأ، والبطاقات الجدولية فيها سهم يفتح القائمة
    الكاملة في sheet. **البطاقات الرقمية الشرائحية مخفية تماماً** (لعبتنا بلا chips).
    صف اللاعب: قميص + شارة مركز ملوّنة (GK/DEF/MID/FWD) + الفريق، وأيقونة القميص:
    🟡 مشكوك، 🔴 غير متاح، ⭐ أفضل فريق الجولة. أُضيفت مفاتيح EN/AR في
    `app_strings.dart`. أُنشئ `app/test/uni_status_tab_test.dart` (اختبارا واجهة).
  - **القرارات**: (أ) أخبار الإصابات تُدار من تبويب **Players** في لوحة الإدارة
    (`status`+`news`, وهي أيضاً مصدر أيقونات القميص)؛ (ب) chips مخفية كلياً؛
    (ج) قيمة التشكيلة = مجموع `uni_players.price` لكل صف عن الخادم.
  - **لم يُنشَر شيء** (بحسب الاتفاق). `flutter analyze` نظيف، وكل اختبارات Flutter تمر
    (162) بعد تحديث اختبار More ليتنقّل إلى تبويب More أولاً.

- **تسجيل إحصائيات GW1 + إصلاح `uni_calculate_gameweek` (2026-12-13)**: طلب إدخال
  إحصائيات مباراتي GW1: **B31 0-1 B30** (`fixture 31a490ef`) و**B33 1-1 B34**
  (`fixture a79da690`).
  - أُدخلت **52 سطر `uni_player_stats`** (B30 13، B31 12، B33 15، B34 12) من تقارير
    المباراتين، وصُحِّحت صفوف كانت أُدخلت من لوحة الإدارة (محمد اسماعيل 60→59′ وCS=خطأ،
    عبد الوهاب assists 1→0، فتح الرحمن 30→31′، يهوذا 56→90′). نظافة CS: تُمنح لكل من
    لعب 60+ دقيقة من الفريق الذي لم يستقبل (B30 فقط).
  - **افتراضات معلنة**: `محمد نور الدين`→محمد معتصم (GK)، `مصطفى خالد`→مصطفى حلبي
    (90′+🟨)، و`الصافي` غير موجود في `uni_players` فتُرك بلا سطر؛ أوقات تبديلي B31
    افتُرضت **60′** (مهنا 60، يوسف إبراهيم 30، ميسرة 60). `محمد موسى` حارس B33 حُفظ
    كما ورد (مصنَّف MID في القاعدة). تبديل الإحصائيات ممكن من اللوحة عند التصحيح.
  - **migration `0047_uni_calculate_gameweek_fix.sql` (مطبّق حيّاً)**: خطأ كامن أُدخل في
    `0045` — الاختيار صار `select f.base_points, f.points_hit, f.auto_subs into v_base,
    v_hits, v_auto, v_found` (3 أعمدة و4 متغيرات)، فبقي `v_found` NULL و`not NULL` لا
    يوقف، فأدخل `uni_squad_results` صفوف NULL وانفجر **لأول فريق بلا snapshot** — أي أن
    أول حساب فعلي كان مستحيلاً. الإصلاح: `into v_base, v_hits, v_auto` + `if not found`.
  - **النتيجة**: `uni_calculate_gameweek(GW1)` = **93 فريقاً محسوباً**، GW1
    `is_finished=true` وGW2 باقية `is_current`؛ النقاط 6–47 (متوسط 31.97). فحص بقعي
    للنقاط صحيح (حسن أحمد هدف+CS+61′=8؛ محمد إبراهيم 30′−طرد=−2؛ أحمد حامد 39′−بطاقتان=−3).
  - **إرسال النتائج**: `push-send {kind:'uni-results', gameweekId:GW1}` →
    `targets:83, failed:0, pruned:0`.

- **إصلاح الإشعارات للدوري الجامعي (2026-12-13)**: الشكوى «الإشعارات لا تعمل أبداً».
  التشخيص: منظومة الـpush كلها كانت مربوطة بجداول التطبيق **القديم**
  (`gameweeks`/`entries`/`entry_gameweek_results`)؛ ودالة `deadline-scan` في
  `push-send` كانت تختار جولة الدوري القديم (مهلة Dec 14 22:34) لا جولة الجامعة
  (GW2، مهلة Dec 14 12:30)، و`app.push_marks` مفتاحُه يشير إلى `app.gameweeks` فلا
  يسجّل جولات الجامعة. وتطبيق الجامعة يعتمد على **push الخادم فقط** (`UniPushSync`)
  لا على الإشعارات المحلية القديمة، لذا لم يصله شيء. (البثّ الإداري للمنشورات كان
  يعمل لأنه يستهدف `device_tokens` المشترك.)
  - **تشخيص مؤكَّد**: FCM مضبوط وسليم (اختبرت مصادقة OAuth + `messages:send`
    بـ`validate_only` فأُقبلت الرسالة ورُفض الرمز الوهمي فقط)، و**98 رمزاً لـ97 مستخدماً**
    (83 منها لأصحاب فرق الجامعة)، و`analyze` نظيف. أي أن الخلل في **الاستهداف** لا التسليم.
  - **migration `0046_uni_push_marks.sql` (مطبّق حيّاً)**: `app.uni_push_marks`
    (FK → `uni_gameweeks`) + view `public.uni_push_marks` (bridging لـPostgREST)
    + صلاحيات service_role — نظير `0032`/`0033`.
  - **`push-send/index.ts`**: `deadline-scan` صار يمسح الدوري القديم و**الجامعة** معاً
    (دالة موحّدة `scanDeadlines`) ويرسل النوافذ المستحقة (24h/1h) مرة واحدة لكل جولة،
    ويرجّع أعداد `targets/failed/pruned` للتشخيص؛ وأُضيف `kind:"uni-results"` يقرأ
    `uni_squad_results` + مالك الفريق ويرسل لكل مدير نقاطه. تذكيرات الجامعة تُرسل
    **لأصحاب الفرق فقط** (`scopedTokens("squad-owners")`).
  - **`admin_stats_tab.dart`**: بعد `uni_calculate_gameweek` يستدعي
    `push-send {kind:'uni-results', gameweekId}` (best-effort، لا يؤثر على النتائج).
  - **تحقّق حيّ**: تشغيل السكربت أعاد
    `uniSent:["24h"], uniGameweek:2` — أي أُرسلت تذكيرات **GW2 (24h)** إلى 83 مالك فريق،
    وسُجّل الصف في `uni_push_marks`، وإعادة التشغيل بلا أثر (idempotent). أُعيد تشغيل
    `kamsa-functions.service`. **160/160 اختباراً خضراء**، `analyze` نظيف، 9 اختبارات Deno خضراء.
  - **تنبيه**: الـ24h تأخّرت (كانت مستحقة 12:30 اليوم) — وصلت الآن عند أول مسح بعد الإصلاح؛
    من GW3 فصاعداً ستصل في وقتها. الـ1h لـGW2 ستصل عند 11:30 (Dec 14) من المؤقّت.
    `deadline-tick.sh` يشدّ كل 5 دقائق بالفعل.

- **تشكيلة الغير + نقاط الجولة الحيّة + تشكيلة الجولة التالية (2026-12-12)**: طلبان:
  (1) عند الضغط على فريق آخر تظهر تشكيلته للجولة السابقة مع نقاطها، ونقاط الجولات
  للفِرق الأخرى؛ (2) فريقي المخصص للجولة التالية، ونقاط **حيّة** للجولة الحالية، وصفحة
  الانتقالات تعرض تشكيلة الجولة التالية. المنطق محاكاة لـFPL (تشكيلات مجمّدة لكل جولة،
  نقاط حيّة أثناء اللعب).
  - **migration `0045_uni_squad_picks.sql` (مطبّق حيّاً)**: جدول `uni_squad_picks`
    (تشكيلة مجمّدة لكل فريق/جولة + سعر الشراء)، ودوال: `uni_snapshot_picks(p_gw)` /
    `uni_snapshot_due_picks()` (تجميد قبل أي تعديل)، `uni_autosub_legal_picks`،
    `uni_score_squad(p_gw,p_squad)` (أساس/سوالب/تبديلات تلقائية)، والقراءة
    **`uni_squad_weeks(p_squad)`** و**`uni_squad_lineup(p_squad,p_gw)`**. أُعيد تعريف
    `uni_advance_gameweeks` (يجمّد التشكيلات قبل نقل `is_current`) و`uni_calculate_gameweek`
    ليحسبا ويخزّنا نتائج الفرق من التشكيلات المجمّدة. RLS: قراءة عامة لأي جولة مرّت
    مهلتها أو لفريقك في النافذة الحالية.
  - **backfill GW1**: بما أن كل الـ81 انتقالاً تخص GW1 (لا انتقالات GW2 بعد)، جُمّدت
    تشكيلات GW1 من صفوف `uni_squad_players` الحالية → **1395 تشكيلة عبر 93 فريقاً**.
  - **التطبيق**: `models.dart` (`UniPick`, `UniSquadWeek`, و`isLive`/`isNextWindow`)،
    `providers.dart` (`uniSquadPicksProvider`, `uniSquadWeeksProvider`,
    `uniRivalSquadProvider`, `uniLiveGameweekProvider`)، شاشة جديدة
    `app/lib/uni/leagues/rival_team_screen.dart` (منتقي جولات + `UniPitch` بنمط النقاط
    + إجمالي الجولة)، ومسار `/leagues/team/:squadId` (قبل `/leagues/:id`)، والصفوف في
    `leagues_screen`/`league_detail_screen` صارت قابلة للضغط.
  - **صفحة النقاط** تفتح افتراضياً على الجولة **الحيّة** (مهلتها مرّت ولم تُحتسب) وتُظهر
    نقاطاً حيّة وإجمالي المدير مع شارة «Live»؛ **My Team/Transfers** تعرضان تشكيلة
    **الجولة التالية** مع رأس «Gameweek N / Open window / Next gameweek».
  - **تحقّق**: `flutter analyze` نظيف، **160/160 اختباراً خضراء** (أُصلح تجاوز RTL بـ320px
    بجعل عنوان الجولة مرناً). حيّاً: دوال القراءة تعمل على فريق حقيقي (`uni_squad_weeks`
    تُعيد GW1 live، `uni_squad_lineup` تُعيد 15 لاعباً بترتيب سليم).
  - **تنبيه**: تشكيلات المنافسين السابقة تُلتقط من هذا الإصدار فصاعداً (FPL كذلك)، عدا
    backfill GW1. **لم يُبنَ APK/ويب بعد** — التغييرات محلية.

- **شعار الويب صار شعار الدوري لا شعار Flutter (2026-12-12)**: كانت أيقونات الويب
  (`app/web/icons/Icon-192|512` والـmaskable و`favicon.png`) افتراضية من Flutter.
  أُعيد توليدها من `app/assets/branding/kamsa_logo_dark.png` (نفس شعار التطبيق/الدخول):
  خلفية `#0A0F0D`، الشعار متمركز، والـmaskable بهامش آمن أكبر، و`favicon.png` بالشعار
  فقط (32px)، وأُضيفت `Icon-180.png`. تحديث `app/web/index.html`
  (`apple-touch-icon` بأحجام 180/192/512 و`icon` 32px) — الـboot badge يستخدم نفس الأيقونة.
  `app/web/` مشترك مع لوحة الإدارة، فأُعيد بناء **kamsa-web وkamsa-admin** ونُشرا (2026-12-12).
  - **تنبيه**: `build_admin.sh` لا ينشر تلقائياً؛ النشر بـ`rsync -a --delete build/web/
    /srv/www/kamsa-admin/` — وقد حذف هذا الملف `robots.txt` (Disallow: /) الموجود يدويّاً
    هناك، فأُعيد إنشاؤه يدويّاً. أي نشر لاحق بـ`--delete` سيحذفه مجدداً (غير مُتتبَّع في git).
  - أداة التوليد المؤقّتة: `/tmp/opencode/make_web_icons.py` (تحتاج `python3-pil`، مُثبّتة).
  - لم تُعدَّ أيقونات أندرويد (الطلب كان للويب).

- **فتح انتقالات الجولة التالية عند انتهاء المهلة (2026-12-12)**: كان `is_current` لا يتقدّم
  إلا عند **إنهاء/احتساب** الجولة عبر `uni_calculate_gameweek`، فتبقى الجولة الحالية «مقفلة»
  بعد مرور المهلة حتى تحتسب السابقة (قد تتأخر ساعات). المطلوب: يُفتح باب الانتقالات للجولة
  الجديدة **فور** انتهاء مهلة السابقة دون انتظار احتسابها.
  - **migration `0044_uni_open_transfers_at_deadline.sql` (مطبّق حيّاً)**:
    - `uni_advance_gameweeks()`: ينقل `is_current` إلى **أول جولة غير منتهية لم تمرّ مهلتها**
      (وعند غياب ذلك: آخر جولة غير منتهية، دون الرجوع للخلف)، ويمنح **الانتقال المجاني
      الأسبوعي** (`least(5, free_transfers+1)`) عند التقدّم لجولة جديدة فقط — بحماية
      `pg_advisory_xact_lock` لتفادي المنح المزدوج. متكرّر الاستدعاء بلا أثر.
    - `uni_assert_editable()`: يستدعي `uni_advance_gameweeks()` أولاً ثم يبقي فحص
      `deadline_passed` (صار volatile).
    - `uni_calculate_gameweek()`: أُزيل منه فتح-الجولة/منح-المجاني (صار في advance عند
      المهلة)؛ يظل يوسم الجولة `is_finished` فقط.
  - **التطبيق `app/lib/uni/providers.dart`**: `uniGameweeksProvider` يستدعي RPC
    `uni_advance_gameweeks` قبل قراءة التقويم، فيُفتح فوراً عند أول فتح/تحديث للتطبيق.
  - **المؤقّت `supabase/deadline-tick.sh` + `supabase/systemd/kamsa-deadline.timer`**: يشدّ كل
    **5 دقائق** (بدل 15) ويتضمّن خطوة `uni_advance_gameweeks()` عبر psql (شبكة أمان حين لا يفتح
    أحد التطبيق). أُعيد تركيب الوحدات وتشغيل الموقّت.
  - **تحقّق**: داخل معاملة مُرجَعة (`ROLLBACK`) — التقدّم GW1→GW2، منح +1 مرة واحدة، تكرار
    الاستدعاء بلا أثر، وإنهاء GW1 بعدها لا يمنح مرة أخرى، و`uni_assert_editable` نجح. حيّاً:
    GW2 صار `is_current` (مهلة Dec 14) والباب مفتوح، `free_transfers=2` للفرق الـ85، وسجل GW1
    (81 انتقالاً) سليم. **160/160 اختباراً خضراء**، `analyze` نظيف، وأُعيد بناء الويب ونُشر.
  - **ملاحظة**: GW2 يبدأ بـ**2 انتقالات مجانية** (1 غير مستخدمة مرّرت + 1 جديدة) وفق قاعدة
    التمرير الحالية (سقف 5) — نفس ما كان سيحدث عند إنهاء GW1 سابقاً. لم يُعد بناء APK (التغيير
    مدفوع بالقاعدة/المؤقّت؛ تغيير التطبيق للفتح الفوري فقط).

- **إصلاح السحب والإفلات في المتصفح (2026-12-12)**: الشكوى «السحب والإفلات لا يعمل في
  المتصفح». السبب الجذري (مُثبت بإعادة إنتاج آلية): لوحة التشكيلة في
  `lib/uni/home/uni_pitch.dart` تستخدم `LongPressDraggable` دائماً، وهو يشترط ضغطاً مطوّلاً
  ~500ms؛ مع فأرة/لوحة لمس في متصفح سطح المكتب لا يبدأ السحب أبداً (يفوز الـscroll)، بينما
  يعمل باللمس على الجوال. سجل وصول Caddy أظهر أن المستخدم المتصل من `41.95.237.157` يستخدم
  `X11; Linux x86_64 … Chrome` (أي سطح مكتب/فأرة). الإصلاح: عند الويب على سطح المكتب
  (`kIsWeb && defaultTargetPlatform ∈ {windows,macOS,linux}`) نستخدم `Draggable` **فورياً**،
  ونُبقي `LongPressDraggable` على اللمس كي لا يتعطّل تمرير الصفحة. تغيير ملف واحد فقط.
  **تحقّق آلي** (Playwright/Chromium headless على Linux ببناء ويب مصغّر يطابق البنية
  `ListView > DragTarget > Draggable داخل InkWell`): السحب **بالفأرة** ينجح مع المنطق الجديد
  ويفشل مع القديم، واللمس ينجح في الحالتين. **160/160 اختباراً خضراء**، `analyze` نظيف، وأُعيد
  بناء الويب ونُشر (`main.dart.js` 1.30MB zstd).
  - **ملاحظة جانبية**: `lib/features/pitch/pitch_screen.dart` (التطبيق القديم عبر `router.dart`)
    فيه `Draggable<int>` مستقل عن تطبيق الجامعة — لم يُمس.
  - **ملاحظة حيّ**: GW1 مقفل الآن (deadline 2026-12-12 13:45 UTC مرّ) لذا السحب معطّل للجميع
    حتى انتهاء الجولة/فتح GW2، وهذا لا علاقة له بالإصلاح.

- **شاشة تحميل/خطأ لنسخة الويب (2026-12-12)**: شكوى «شاشة بيضاء على Redmi Pad Pro».
  بعد الفحص: البناء سليم (تطابق md5 للملفات المنشورة)، ويعمل في متصفح عادي وعلى
  واجهة مستخدم Redmi (UA) بلا أخطاء JavaScript — أي أن المشكلة على جهاز المستخدم/متصفحه.
  أضفت في `app/web/index.html` شاشة إقلاع بهوية التطبيق (شعار + «جارٍ التحميل…») وإظهار
  أخطاء `error`/`unhandledrejection` برسالة بدل الصفحة البيضاء، وإخفاء الشاشة تلقائياً
  بعد ظهور `flt-glass-pane`، وتنبيه إن لم يبدأ التشغيل خلال 15 ثانية. نُشر مباشرةً إلى
  `/srv/www/kamsa-web/index.html` (لا حاجة لإعادة بناء Flutter)؛ وأُضيف `log` لموقع
  `kamsa.162...` في Caddyfile (سجل وصول للتشخيص) وأُعيد تحميل Caddy. المتبقي: معرفة
  متصفح الجهاز والسبب الفعلي.
  - **ضغط الأصول (2026-12-12)**: كان Caddy يرسل غير مضغوط — `main.dart.js` **4.33MB** و
    `canvaskit.wasm` **7.23MB**، ما يُطيل شاشة التحميل على الجوال. أُضيف `encode zstd gzip`
    لموقع `kamsa.162...`؛ القياس بعدها: `main.dart.js` 4.33MB→**1.30MB**،
    `canvaskit.wasm` 7.23MB→**3.01MB** (zstd). **تنبيه: الكانفيج في `/srv/caddy/Caddyfile`
    خارج الريبو** (غير متعقَّب في git)؛ سجّلت التعديلات هنا فقط: `log` + `encode zstd gzip`.

- **إعفاء انتقالات الجولة الأولى من الغرامات (2026-12-12)**: القاعدة المطلوبة: «الجولة
  الأولى بلا سوالب، وتبدأ الغرامات من الجولة الثانية». صُفِّر `points_hit` **لكل** انتقالات
  GW1 (كانت 24..44 لكل فريق؛ إجمالي 81 انتقالاً) وأُعيدت **الانتقالات المجانية** التي
  استهلكتها GW1 خطأً (ضبط `free_transfers` = 1 لمَن صار 0؛ 31 فريقاً). النتيجة: **78 فريقاً،
  كلهم 0 غرامة، وأقل `free_transfers` = 1**. تغيير **بيانات حيّ فقط** (لا migration ولا كود
  ولا APK). الجولة الثانية ستُحسب بقواعدها العادية تلقائياً (الأول مجاني ثم -4 لكل انتقال)
  عبر `uni_apply_transfers`، و`uni_calculate_gameweek` يقرأ الغرامات من نفس العمود فتبقى 0
  للجولة الأولى. (أُسقط سابقاً -24 الخاص بـsafsaf ضمن هذا الإصلاح.)

- **نسخة ويب للآيفون (Flutter Web) — منشورة (2026-12-12)**: بُني تطبيق الجامعة للويب
  ليستخدمه أصحاب الآيفون من Safari/PWA (لم يكن هناك مسار iOS). التفاصيل:
  - **مدخل جديد `lib/web_main.dart`**: يقرأ إعداد Supabase من
    `--dart-define=SUPABASE_URL/SUPABASE_PUBLISHABLE_KEY` بدل `.env` (المتصفح يمنع نداء
    `http://…:54321` الداخلي — mixed content — والعنوان الداخلي غير قابل للوصول من جهاز
    آخر)، ويحفظ الجلسة عبر SharedPreferences (localStorage)، ويعيد استخدام `UniApp` كما هو.
    مدخل الأندرويد `uni_main.dart` لم يُمس.
  - **`web/index.html` + `web/manifest.json`**: وسوم PWA للآيفون
    (`apple-mobile-web-app-capable`، `status-bar-style=black-translucent`، `apple-touch-icon`)،
    `theme-color`/`background_color` = `#0A0F0D`، والعنوان عربي «فانتازي كمسا».
  - **`tool/build_web.sh`**: يبني `-t lib/web_main.dart` وينشر بـ`rsync --delete` إلى
    `/srv/www/kamsa-web` (على نمط `build_admin.sh`).
  - **Caddy** (`/srv/caddy/Caddyfile`): كتلة `kamsa.162.35.15.216.nip.io` تخدم
    `/srv/www/kamsa-web` مع `try_files {path} /index.html` (توجيه SPA) و`no-store` للـindex
    و`no-cache` لعامل الخدمة. أُعيد تحميل Caddy.
  - **تحقّق حيّ**: الموقع `https://kamsa.162.35.15.216.nip.io/` يُرجع `200` بشهادة صالحة،
    `main.dart.js` و`flutter_bootstrap.js` يُخدَمان؛ تسجيل الدخول من أصل الموقع ينجح
    (`access_token`) وCORS للـauth/REST مفتوح. **160/160 Flutter خضراء**، `analyze` نظيف.
  - **رابط «العب في المتصفح»** أُضيف إلى `docs/index.html` (GitHub Pages) مع إرشاد
    «إضافة إلى الشاشة الرئيسية» على الآيفون.

- **استعادة الدوري العام + مواعيد الجيموويك وإخضرار pgTAP كاملاً (2026-12-12)**: بعد
  التصفير كانت حزمة pgTAP حمراء في موضعين غير مرتبطين بإصلاحات التشكيلة:
  (1) `uni_core_test` #24 — صف `uni_leagues` الافتراضي (`University League`/`UNI-2026`)
  الذي يزرعه `0020` حُذف مع باقي الدوريات؛ (2) `batch31_12_test` #24-25 — انحرف موعد GW1
  إلى 13:00 UTC فكسر ثابتة «كل موعد ساعة قبل أول ضربة» (أول ضربة 13:30 UTC). الإصلاح
  migration **`0043_uni_restore_public_league_and_deadlines.sql`** (كلاهما idempotent):
  إعادة إدراج الدوري العام (`on conflict (code) do nothing`) وإعادة فرض الثابتة
  (`deadline = min(kickoff_at) - 1h` للجيموويكات المخالفة فقط). طُبّق حيّاً؛ **كل pgTAP
  أخضر: 334/334، و12 ملفاً**. لا تغيير في الكود ولا حاجة لإصدار APK.

- **إصلاح فشل تغيير القائد ونائبه معاً (2026-12-12)**: شكوى «عند تغيير الكابتن ونائب
  الكابتن معاً يحدث خطأ». السبب الجذري (أُعيد إنتاجه حيّاً): `uni_set_captain` يكتب علَمَي
  `is_captain`/`is_vice` في `UPDATE` واحد، والفهرسان الجزئيان `uni_squad_one_captain` /
  `uni_squad_one_vice` **غير مؤجّلين**، فينتج تعارض عابر `23505` لحظة ترقية لاعب ونزع الشارة
  من القديم (والتبديل بينهما يتعارض في كل ترتيب تنفيذ). الإصلاح migration
  **`0042_uni_captain_swap_fix.sql`**: تصفير العلَمين في جملة مستقلة أولاً ثم الإسناد كما
  هو — بلا تغيير القيود، على نمط `0041`. طُبّق حيّاً وتحقّق عبر HTTP كـ`admin@admin.com`
  (تبديل قائد↔نائب ثم إرجاع): كلا النداءين `HTTP 204`. اختبار انحدار في
  `uni_home_rpc_test.sql` (تبديل القائد والنائب) — **53/53 خضراء**. **سيرفري فقط — لا حاجة
  لإصدار APK**.

- **إصلاح فشل حفظ التشكيلة عند تبديل أساسي/بديل (2026-12-12)**: شكوى «عند تغيير لاعب
  من أساسي لبديل: حدث خطأ ما، تعذر حفظ التشكيلة». السبب الجذري (أُعيد إنتاجه حيّاً بالـRPC):
  `uni_set_lineup` يوسم مقاعد البدلاء `sub_order` 1..4 داخل جملة `UPDATE` واحدة، وفهرس
  `uni_squad_sub_order` **غير مؤجّل (non-deferrable)**، فينتج تعارض عابر `23505 duplicate
  key` لحظة التبديل (لاعب بديل جديد يأخذ `sub_order` القديم قبل أن يُنقل اللاعب الخارج إلى
  الأساسيين). الإصلاح migration **`0041_uni_lineup_sub_order_fix.sql`**: تصفير عمود
  `sub_order` للفريق في جملة مستقلة (NULL مستثنى من الفهرس الجزئي) ثم تنفيذ الـUPDATE كما
  هو — بلا تغيير القيود، على نمط إصلاح `0040` للانتقالات. طُبّق حيّاً وتحقّق عبر
  `127.0.0.1:54321` كـ`admin@admin.com` (تبديل MID أساسي↔بديل ثم إرجاع): كلا النداءين
  `HTTP 204`. اختبار انحدار حتمي في `uni_home_rpc_test.sql` («عكس ترتيب البدلاء» يتعارض في
  كل ترتيب تنفيذ) — **50/50 خضراء** لذلك الملف. **سيرفري فقط — لا حاجة لإصدار APK**: كل
  الأجهزة المثبّتة تعمل الآن. ملاحظة: فشلان سابقان غير مرتبطين في `uni_core_test` #24
  (دوري `UNI-2026` العام محذوف ضمن التصفير) و`batch31_12_test` #24-25 (موعد GW1 عُدّل
  إلى 13:00) — بيانات حيّة لا علاقة لها بالتغيير.

- **تخطّي صفحة اختيار الفريق عند الأدمن (2026-12-12)**: بعد التصفير، كان الأدمن بلا
  فريق، وكان `router.dart` **يستثني الأدمن** من بوابة «لا فريق → `/squad`»، فيهبط مباشرةً
  على الرئيسية ويظهر «فريقي» خالياً — لا شاشة اختيار فريق. الإصلاح: صار الجميع (بمن فيهم
  الأدمن) يُحوَّلون إلى `/squad` عند غياب الفريق، مع استثناء مسارَي `/admin` و`/update`
  للأدمن فقط حتى لا يُقفل خارج اللوحة. وأُضيف **زر لوحة الأدمن** في ترويسة `squad_screen`
  (يظهر للأدمن وحده، `uniIsAdminProvider`) للوصول إلى اللوحة قبل بناء الفريق. اختباران
  جديدان في `uni_squad_test.dart` (يظهر للأدمن/يُخفى عن المدير). `flutter analyze` نظيف
  و**160 Flutter** خضراء. **صدر كـv2.5.2** (arm64 23,271,923 بايت، بصمة
  `10ef09cca8dc063748d4ee2aa72adc44565734807c45dc1d951d5ad1fdd71e7a`)، منشور **Latest**،
  والدالة تُرجع `2.5.2` ورابط الأصل يعمل علناً (200) — وتظهره صفحة GitHub Pages تلقائياً.

- **تصفير المستخدمين + كلمة مرور الأدمن (2026-12-12)**: حذف كل الحسابات عدا
  `admin@admin.com` (حذف `auth.users` يُسلسل إلى `app.profiles`/`uni_squads` وسقط
  `uni_squad_players`/`uni_transfers`/`uni_squad_results`)، وحذف كل المحتوى المولَّد من
  المستخدمين (`uni_posts`، `uni_leagues`، كل `uni_squads`، `app.entries`،
  `app.device_tokens`) — فأصبحت لوحة الترتيب فارغة تماماً. بقي حساب الأدمن وحده (role
  admin) وكلمة مروره صارت `admin1234` عبر
  `crypt('admin1234', gen_salt('bf', 10))`. **تحقّق حيّ**: تسجيل الدخول بالكلمة الصحيحة
  يعيد access_token، والخاطئة `400`. نسخة أمان قبل التصفير:
  `backups/users_before_reset_20261212_090640.sql`. بيانات اللعبة (116 لاعباً، 3
  جيمويك، 6 مباريات) محفوظة كما هي.

- **صفحة هبوط على GitHub Pages + المستودع صار عامًّا (2026-12-12)**: بطلب المستخدم،
  صار المستودع **عامًّا** (`gh repo edit --visibility public`) — لا أسرار مُلتزَمة (تحقّق
  من `ghp_`/JWT/service_role). أُنشئت صفحة واحدة `docs/index.html` (RTL عربي، ثيم غامق
  بلون التطبيق، شعار KaMSA) تعرض التطبيق وآخر إصدار وزر **تنزيل مباشر** للـAPK (تجلب
  بيانات الإصدار من دالة `latest-release` ثم GitHub API كاحتياط)، ونُشرت عبر Pages من
  فرع `main`/`docs`: **https://mohammed262626.github.io/Fantasy-KL/** (HTTP 200). أثر
  جانبي مفيد: بما أن المستودع صار عامًّا، صار رابط تحميل أصل الإصدار يعمل دون مصادقة،
  فيعمل **تنزيل التحديث داخل التطبيق** أيضاً (كان سيفشل 404 والمستودع خاص). ثم بطلب
  المستخدم سُمّيت الصفحة **«دوري فانتازي كلية الطب»** وحُذف ما لا يهم المستخدم (التحقق
  SHA-256، رابط كل الإصدارات، ملخّص التغييرات الخام، تذييل GitHub/Actions) — بقي التطبيق
  وآخر إصدار وزر التنزيل وملاحظة التثبيت والميزات.

- **إصلاح فحص التحديث داخل التطبيق — POST كان يُرفض 405 (2026-12-12)**: عميل Dart
  (`FunctionsClient.invoke`) يرسل **POST** افتراضياً، ودالة `latest-release` كانت تسمح
  بـ`GET` فقط، فترجع `405 {error: method_not_allowed}` ويفشل الفحص صامتاً (ثم يسقط للـGitHub
  العام، والريبو خاص فيفشل أيضاً) — أي أن **فحص التحديث لم يعمل قط**. الإصلاح **سيرفري فقط**:
  `supabase/functions/latest-release/index.ts` صار يقبل `GET` و`POST` (مع تحديث
  `Access-Control-Allow-Methods`). أُعيد تشغيل `kamsa-functions.service`؛ تحقّق: `POST` يعيد
  `200` مع `version: 2.5.0`، و`GET` كما هو. **يعمل لكل الأجهزة المثبّتة دون تحديث التطبيق.**

- **إصلاح «فريقي» العالقة بعد الانتقال (2026-12-12)**: بعد تأكيد انتقال، كان
  `_syncFromSquad` في `my_team_tab.dart` يرى أن التشكيلة المحلية تختلف عن تشكيلة السيرفر
  الجديدة فيعتبرها «تعديلات غير محفوظة» ويحتفظ بها — فتبقى **التشكيلة القديمة** (بما فيها
  اللاعب المُباع) مع 10 لاعبين وحالة تعديل وهمية. أضيف: إن كان أي لاعب مُدرَج غير موجود في
  قائمة الفريق الآن (بيع)، تُسقط التعديلات المحلية وتُعتمد تشكيلة السيرفر. اختبار انحدار
  جديد في `uni_home_test.dart` («a transfer refresh drops the sold player») **يفشل قبل
  الإصلاح ويمرّ بعده**. **يحتاج إصدار تطبيق جديد (v2.5.1) للوصول للمستخدمين.**

- **إصدار v2.5.0 (2026-12-12)**: بناء arm64 بـ`flutter build apk --release --split-per-abi
  --target-platform android-arm64 -t lib/uni_main.dart --build-name=2.5.0 --build-number=50`
  (R8 مشغّل، 587 ثانية) → `app/build/uni-v2.5.0-arm64.apk` (23,271,823 بايت، بصمة
  `013b9fc0cee8418ec9fd5c7fc1e45ee475518dd4be3b74387fe351fb3c987259`)، ونُشر كإصدار
  **`v2.5.0` (Latest)** مع `.sha256`. يضمّ الميزات الخمس + الوضع الغامق + إصلاح الانتقالات.
  تحقّق: دالة `latest-release` تُرجع `2.5.0` والأصل والبصمة المنشوران يطابقان المحلي.
  commit `f194395` مدفوع إلى `main`.

- **إلغاء الوضع الفاتح — الغامق صار الأساسي (2026-12-12)**: بطلب صريح، صار التطبيق
  **غامقاً دائماً** مع **إخفاء منتقي المظهر** (System/Light/Dark) من «المزيد»، **دون حذف
  الكود**: في `app.dart` يُقرأ `themeMode` كما هو لكن التوهج الممرَّر صار `Brightness.dark`
  ثابتاً؛ وفي `more/more_screen.dart` عُطّل صف «Appearance» و`_ThemeSeg` بتعليق سطري (مع
  `// ignore: unused_element`). استرجاع الوضع الفاتح لاحقاً = الرجوع عن هذين التعديلين فقط.
  `flutter analyze` نظيف و**157 Flutter** خضراء.

- **إصدار v2.4.1 (2026-12-12)**: بناء arm64 بـ`--build-name=2.4.1 --build-number=41` →
  `app/build/uni-v2.4.1-arm64.apk` (23,206,939 بايت، بصمة
  `20c27436f966fbdf2675d6cb6a77fed3b1acd1f5999242a2493232ae0900a8c1`) ونُشر كإصدار
  **`v2.4.1` (Latest)** مع `.sha256`. إصدار صيانة لإثبات مسار التحديث التلقائي: دالة
  `latest-release` تُرجع `2.4.1`، والبصمة المنشورة طابقـت المحلية. (الميزات الخمس لم تكن
  بعد في هذا الإصدار.)

- **إصلاح خطأ تأكيد الانتقالات — `uni_squad_sub_order` (2026-12-12)**: كان
  `uni_apply_transfers` **يُدخل اللاعب الجديد مُعاداً استخدام `sub_order`/`slot` الخاصين
  بالخارج، ثم يحذف صفّ الخارج**. و`uni_squad_sub_order` فهرس فريد **غير مؤجَّل**
  (`not deferrable`)، فيفشل انتقال أي **لاعب احتياطي** (`sub_order` 1..4) برسالة
  `duplicate key value violates unique constraint "uni_squad_sub_order"`؛ ونفس ترتيب
  INSERT-before-DELETE كان يهدّد `uni_squad_one_captain`/`one_vice` عند بيع القائد/النائب.
  شُخّص حيّاً على سيناريو المالك (فريق `b8d5845f…`: وسط احتياطي 5.8 → وارد 6.2). الإصلاح في
  `supabase/migrations/0040_uni_transfer_inplace.sql`: بدل INSERT+DELETE صار **UPDATE في
  المكان** (`player_id` و`purchase_price` فقط) فيبقى `slot`/`sub_order`/`is_starter`/شارة
  القائد كما هي، بلا تكرار عابر، ودون أي مساس بالقيد. **مطبّق حيّاً** عبر
  `supabase migration up` (سُجّل `0040` في `schema_migrations`). تحقّق حيّ: نفس السيناريو
  نجح والصف الوارد ورث `sub_order`=3 وslot=14، وانتقال القائد ورّث الشارة (قائد واحد ونائب
  واحد). اختبارات انحدار جديدة في `uni_home_rpc_test.sql` (احتياطي/قائد/دفعة انتقالات/
  تفرد `sub_order`) — الملف **46/46** و`supabase test db` **PASS** (الإجمالي **327 pgTAP**).

- **خطأ الانتقالات: رسالة عربية ودّية لا رسالة قاعدة البيانات (2026-12-12)**: كان
  `_friendly` يُلحق الرسالة الخام (`duplicate key value violates unique constraint …`)
  بالتوست في `transfers_tab.dart`، وكذلك في `squad_screen.dart` (حفظ التشكيلة) و
  `my_team_tab.dart` (حفظ الخط) و`auth_screen.dart` (كان يُرجع نص الخطأ الخام). صار الفرع
  الافتراضي في الأربعة رسالة عربية عامة («حدث خطأ ما. يرجى المحاولة مرة أخرى.»/
  «حدث خطأ ما. تحقّق من اتصالك.») دون أي نص من قاعدة البيانات. `flutter analyze` نظيف
  و**157 Flutter** خضراء. لا مسح شامل: لا يوجد أي `$raw` متبقٍ في `app/lib/uni/`.

- **تنفيذ 5 ميزات (2026-12-12، في شجرة العمل — بانتظار بناء v2.5.0)**:
  1. **شعار KaMSA الحقيقي**: ويدجت `KamsaLogo` في `widgets.dart` (يحمل
     `assets/branding/kamsa_logo_dark.png` على لوح كحلي ليبقى مقروءاً في الفاتح والداكن)،
     ويظهر في `splash_screen.dart` (232) وفي `auth_screen.dart` (156) بدل `UniLogo`.
  2. **اختيار تلقائي مختلف كل ضغطة**: `_autoPick` في `squad_screen.dart` يخلط السوق
     (`Random`) بمحاولات متعددة (`_randomDraw`) مع الحفاظ على الحصص 2/5/5/3 والموازنة
     ≤100.0 وحد 4 لكل ناد، ويرجع للأرخص عند تعذّر سحب عشوائي كامل (`_cheapestDraw`).
  3. **قائد ونائب تلقائي بعد أول تشكيلة**: بعد نجاح `uni_create_squad` يستدعي
     `_assignInitialArmband` (أقوى أساسيين بالسعر) عبر `uni_set_captain` مع رجوع لكتابة
     صفوف مباشرة عند رفض RPC (بعد الموعد).
  4. **العربية افتراضية**: `kUniDefaultLanguage = 'ar'` في `settings.dart` (الإنجليزية
     تبقى متاحة وLTR).
  5. **تغيير اسم الفريق**: صف جديد في `more/more_screen.dart` يحدّث بيانات المصادقة
     (`team_name`/`display_name`) وصف `uni_squads.name` (الترتيب يقرأها)، مع مفاتيح عربية
     جديدة ومفتاح «تغيير اسم الفريق».

- **إصدار v2.4.0 — التعريب الكامل (2026-12-11)**: بناء arm64 بـ`--build-name=2.4.0
  --build-number=40` → `app/build/uni-v2.4.0-arm64.apk` (23,206,935 بايت، بصمة
  `6f23abfec38f0c82f8546f5557ad208c27164b37d401c8484c26e1ed54c567c5`) ونُشر كإصدار
  **`v2.4.0` (Latest)** مع `.sha256`. يضمّ: ألوان الوضع الفاتح، دعم العربية
  (`AppStrings` مفتاح إنجليزي → قيمة عربية، مع الرجوع للإنجليزية عند غياب المفتاح)،
  RTL للعربية فقط وLTR للإنجليزية، منتقي اللغة في `more_screen`، منتقي الدفعة عند
  التسجيل (`kUniBatches` → `raw_user_meta_data.batch` → `app.handle_new_user`)،
  وتعريب كل الشاشات ولوحة الإدارة. تحقّق: دالة `latest-release` تُرجع `2.4.0`،
  والأصل والبصمة المنشوران يطابقان المحلي. Commits: `b1ee68e` (آخر تحديث ترجمة)؛
  `flutter analyze` نظيف و**157** خضراء.

- **تعريب تطبيق الجامعة — لوحة الإدارة (2026-12-11)**: عُرّبت تبويبات الإدارة كلها:
  `admin_screen.dart` (الأقسام + درع ADMIN)، `admin_gameweeks_tab.dart` (+ `_GwDialog`)،
  `admin_feed_tab.dart` (+ `_PostDialog`)، `admin_players_tab.dart` (+ حوار اللاعب)،
  `admin_fixtures_tab.dart` (+ حوار المباراة وحوار النتيجة)، `admin_stats_tab.dart`
  (+ حوار الإحصاءات). النمط: `AppStrings.of(context).t('English')` مع خريطة `_ar` الإنجليزية
  كمفتاح، و`_t()` محلي في الويدجت. أُضيفت نحو 190 مفتاحاً عربياً جديداً. تُركت رموز
  غير قابلة للترجمة بالإنجليزية عمداً: `GK/DEF/MID/FWD`، `B<رقم>`، `GW<رقم>`، شعار `ADMIN`.
  تنظيف مفاتيح مكرّرة (`Admin Panel`·`Clean sheet`·`of`). `flutter analyze` نظيف و
  **157 Flutter** خضراء. Commit `a329b98`.

- **تعريب تطبيق الجامعة — الشاشات الطلابية (2026-12-11)**: أُضيفت طبقة `AppStrings`
  (`app/lib/l10n/app_strings.dart`) + مزوّدو اللغة (`uniLocaleProvider`، `setLanguageCode`)
  في `settings.dart`، ومندوبو MaterialApp في `app.dart` (الإنجليزي يبقى LTR، والعربي وحده
  RTL). عُرّبت: `shell.dart` (التاب السفلي)، `more_screen.dart` (منتقيا اللغة والمظهر)،
  `auth`، ثم `home/*` (`home_screen`، `my_team_tab`، `points_tab`، `uni_pitch`،
  `transfers_tab`، `replacement_screen`)، `leagues/*`، `fixtures`، `feed`، `splash`،
  `update/*`. تُركت أسماء العلامة بالإنجليزية (`University Fantasy League`، `UNIVERSITY`).
  اختبار جديد `test/uni_settings_test.dart`. Commits: `0e8624b`، `953c065`، ثم commits
  الإدارة/الجولات/الأخبار/الانطلاق.

- **إصلاح شريط التاب السفلي على الأجهزة اللوحية (2026-12-11، v2.3.2)**: السبب الحقيقي
  (من الاسكرين) أن `Scaffold` يمرّر لـ`bottomNavigationBar` قيد ارتفاع = **كامل الشاشة**،
  وعمود العنصر في `_NavItem` كان `mainAxisSize` الافتراضي = max فيتمدّد كل زر لارتفاع
  الشاشة: الكبسولة الخضراء تمتدّ عمودياً، والأيقونات تتوسّط، و**المحتوى ينهار لصفر**
  (شاشة داكنة فاضية). الحل في `app/lib/uni/shell.dart`: إخراج الشريط في ويدجت عام
  `UniBottomNav` مع `mainAxisSize: MainAxisSize.min` للعنصر و`Center(heightFactor: 1)`
  للكبسولة فتصبح بارتفاع الشريط فقط، مع الإبقاء على تقييد العرض 560 ووسطه للتابلت.
  (محاولة v2.3.1 بتقييد العرض فقط لم تكن كافية، وحُذف إصدارها.)
  اختبار انحدار جديد `test/uni_shell_nav_test.dart` يثبّت ارتفاع الشريط على الهاتف
  والتابلت. `flutter analyze` نظيف و**157 Flutter** خضراء. بناء `2.3.2 (+39)` بـ328s →
  `app/build/uni-v2.3.2-arm64.apk` (27.3MB، بصمة
  `aa6b9268db8f9f768a137a3d9c4bdba3ed11f74a87571e60b891379aef79c6ae`) ونُشر كإصدار
  **`v2.3.2` (Latest)** على GitHub مع `.sha256`؛ دالة `latest-release` تُرجع `2.3.2`.
  تحقّق المُحدِّث: `apkAsset` يختار `uni-v2.3.2-arm64.apk`، والبصمة تطابقه، و
  `REQUEST_INSTALL_PACKAGES` + FileProvider (`open_filex`) موجودان لمسار التثبيت.

- **جدول الجولات: ثلاث جولات (2026-12-11)**: `0038_uni_reset_gameweeks.sql` مسح كل
  الجولات وأعاد جولة واحدة، ثم `0039_uni_gw_split_three_rounds.sql` **قسّمها إلى ثلاث
  جولات من مباراتين** بنفس المواعيد (3:30م / 13:30 UTC):
  - **GW1** (مفتوحة/current): السبت 12 ديسمبر 33×34 · الأحد 13 ديسمبر 31×30،
    الموعد **12 ديسمبر 2:30م**.
  - **GW2**: الاثنين 14 ديسمبر 33×12 · الثلاثاء 15 ديسمبر 31×35، الموعد **14 ديسمبر 2:30م**.
  - **GW3**: الأربعاء 16 ديسمبر 34×12 · الخميس 17 ديسمبر 35×30، الموعد **16 ديسمبر 2:30م**.
  - كل موعد = ساعة قبل أول انطلاق في الجولة. GW2/GW3 تُفتحان عند إغلاق السابقة من لوحة
    الإدارة (زر Calculate). المجموعتان: **G1 = 30/31/35** و**G2 = 33/34/12**. الفرق
    وفريق المدير «فانتاستك» كما هو. حُدّث `batch31_12_test.sql` (3 جولات × مباراتان).
    الإجمالي **314 pgTAP** خضراء.

- **تصفير الحسابات والنتائج (2026-12-11)**: حُذف كل حساب عدا **`admin@admin.com`**
  (`delete from auth.users where email <> 'admin@admin.com'` — الحذف يتسلسل: البروفايل،
  الفريق، لاعبو الفريق، الانتقالات، النتائج، توكنات الأجهزة، الجلسات)، وحُذفت كل النتائج
  (`uni_squad_results` = 0) والانتقالات (`uni_transfers` = 0) والإحصاءات (= 0).
  المتبقي: **حساب المدير + فريقه «فانتاستك» (15 لاعباً)**، الجولة 1 تبقى `is_finished`
  بنتيجة 0-0 بلا سجل نقاط، جدول الجولة 2 كما نُشر، الدوري والمنشور المثبّت، وتطبيق KaMSA
  القديم لم يُمس. نسخة احتياطية قبل الحذف:
  `backups/users_before_reset_20261211.sql`. `supabase test db` بقي **305 خضراء**.
  (لم يُطلب حذف فريق المدير ولا إعادة الجولة 1 إلى «مجدولة»؛ قابل للتغيير عند الطلب.)

- **إضافة الدفعة 31 والدفعة 12 + جدول المجموعات للجولة 2** (2026-12-11):
  - `0035_uni_batch31.sql`: نادي `B31` «Batch 31» + **20 لاعباً** (GK 2 · DEF 7 ·
    MID 10 (بما فيها 6 أجنحة تُحتسب وسطاً كما في FPL) · FWD 1)، بأسعار معادلة 0030.
  - `0036_uni_batch12.sql`: نادي `B12` «Batch 12 Labs» + **15 لاعباً** (GK 1 ·
    DEF 4 · MID 5 · FWD 5). ملاحظة: حارس واحد فقط (البراء عادل).
  - `0037_uni_gw2_group_schedule.sql`: المجموعتان **G1 = 30/31/35** و**G2 = 33/34/12**؛
    استُبدلت مباراتا الجولة 2 القديمتان بـ**6 مباريات** (كل نادٍ يلعب مرّتين — جولة
    مزدوجة)، انطلاقاً من السبت 12 ديسمبر الساعة **3:30م** (13:30 UTC) حتى الخميس 17،
    والموعد النهائي للانتقالات **2:30م** (ساعة قبل أول انطلاق). GW1/GW3 والتشكيلات
    والنتائج لم تُمس.
  - اختبار جديد `batch31_12_test.sql` (18 pgTAP): الأندية، التوزيعات 2/7/10/1 و1/4/5/5،
    لا تكرار أسماء، قراءة المدير، 6 مباريات، الترتيب، والموعد = انطلاق − ساعة.
    الإجمالي: **305 pgTAP** خضراء. لا تغيير في كود التطبيق (الفلاتر ديناميكية) ولا APK.

- **إصدار ونشر v2.3.0** (2026-12-07): بناء full arm64 بـ **817s**،
  `build/uni-v2.3.0-arm64.apk` **22.5MB** (versionName 2.3.0، versionCode 4036،
  applicationId `com.kamsa.fantasy_kl`)، بصمة
  `cf894f5c3e8fb913e7f71878c3402af9eacc034efb854d55bf6cab0345f76fc4`.
  `flutter analyze` نظيف و**154 اختباراً** خضراء قبل النشر. release منشور وlatest:
  `https://github.com/Mohammed262626/Fantasy-KL/releases/tag/v2.3.0` — بصمة الأصل
  المنشور طابقت المحلية بعد التنزيل.

- **v2.3.0 — تبديل الحساب + دفع FCM حقيقي + إعادة تصميم لوحة الإدارة**:
  - **المرحلة 1 — إصلاح تبديل الحساب** (`54f06e4`): `invalidateUniUserData()`
    يمسح كل الكاشات المرتبطة بالمستخدم؛ يُستدعى من مستمع المصادقة في الراوتر ومن الخروج؛
    تُسقط التعديلات المرحّلة عند تغيّر المستخدم/الفريق. اختبار `uni_account_switch_test.dart`.
  - **المرحلة 2 — دفع حقيقي من السيرفر** (`61bca20`): `PushService` في `uni_main.dart`،
    و`UniPushSync` (تسجيل التوكن + فتح المسار عند الضغط + توست قابل للنقر للرسائل الأمامية)
    مع `uniRouteFor` لتحويل مسارات التطبيق القديم. أنواع push: منشور جديد + نتيجة جولة +
    تذكير موعد نهائي. `push-send` صار يقرأ **عروض `public` الجسرية** بدل `app.*` (لأن مخطط
    `app` غير مكشوف لـPostgREST): migrations `0032_push_marks` (إزالة التكرار)،
    `0033_push_bridge` (عروض عامة)، `0034_push_grants` (صلاحيات service_role).
    مؤقت systemd `kamsa-deadline.timer` (كل 15 دقيقة) يستدعي `deadline-scan`.
    اختبارات `uni_push_test.dart` + `fcm_test.ts` (9 Deno).
  - **المرحلة 3 — لوحة الإدارة على نظام التصميم** (`5364fbe`): كل حوارات
    `AlertDialog` صارت `showUniSheet` + `UniSheetFrame` (بطاقة مركزية ≥700px، ورقة سفلية
    على الهاتف)، `showUniConfirm` للتأكيدات المدمّرة، توست بدل SnackBar في تبويب Stats،
    وتوكنات بدل الألوان القديمة. اختبارات `uni_admin_test.dart` (8).
  - **الفحوص**: `flutter analyze` نظيف و**154 Flutter** خضراء.

- **إعادة تصميم شاشات تطبيق الجامعة حسب نظام التصميم (light+dark)**: طُبّق النظام على
  التطبيق الحقيقي `app/lib/uni/*` دون تغيير المنطق/البيانات/أسماء الحقول/مسارات API.
  - **الثيم**: `uni/theme.dart` صار مصدر الرموز الوحيد مع `Uni.brightness` تُضبط من
    `buildUniTheme`؛ فاتح `#f2f5ee`/`#dce3d5`/`#2d5a00` (نص `#10170f`)، داكن
    `#0a0f0d`/`#17221c`/`#b8f52a` (نص `#eef3ea`)؛ ثانوي 62%، فواصل 16%، تحذير
    `#b42318`/`#ff8a80`، نقطة إصابة `#d92d20`. خط Cairo مضمّن محلياً.
  - **الشِل**: شريط سفلي كبسولة عائمة (0.75rem، ظل خفيف)، التبويب النشط بخلفية accent 16%.
  - **الملعب**: `uni_pitch.dart` أُعيد بناؤه — سطح محايد، أطقم الدفعات (body/sleeve/رقم)،
    شارة C + خط سفلي 3px بالـaccent، أسماء طويلة تتقلص تلقائياً، نقطة `!` حمراء لغير المتاح.
    **حُذف مؤشر صعوبة المباراة وكل صفوف الدليل تحت الملعب** (ممنوعة).
  - **اختيار التشكيلة**: أطقم، فتحات فارغة `+`، بطاقة الميزانية + Auto-pick/Clear، شريط
    سفلي دائم بالمبلغ + زر «Pick n more players» → «Review & confirm» مع ورقة مراجعة.
  - **الخلاصة (Feed)**: حالة القراءة محلياً (`feed/feed_prefs.dart`)، عدّاد غير المقروء،
    ✓✓ تعليم الكل، شرائح نوع بعدّادات، مفتاح «غير المقروء فقط»، تجميع Today/Yesterday/Earlier،
    نقطة غير مقروء، ورقة إجراءات المنشور، وورقة إعدادات (Push/ساعات الهدوء — محلية).
  - **مشترك**: `showUniToast` (توست زاوية ×، 4s، 16rem، الأخطاء هنا لا inline) و
    `showUniSheet` (بطاقة مركزية ≥700px). طُبّقت على squad/my-team/feed/more/auth/update/transfers.
  - **التنظيف**: `Uni.lime→accent`، `Uni.red→warn` عبر كل الشاشات، وإزالة صفوف الدليل.
  - **الاختبارات**: `flutter analyze` نظيف و**148 Flutter** خضراء (حُدّثت نصوص الأزرار في
    `uni_squad_test.dart`/`uni_home_test.dart`).
  - **ملاحظات (لم تُطبّق)**: (1) لا يوجد حقل بيانات مخصص للإصابة/الإيقاف — استُخدم
    `UniPlayer.isActive` كنقطة حمراء؛ (2) لا Web Push/PWA في Flutter — إشعارات الـFeed
    محلية والدفع يبقى من السيرفر؛ (3) «الشريط العائم السياقي» نُفّذ كورقة إجراءات بدل شريط
    عائم منفصل (قيد إطار Flutter). التفاصيل في ردّ التسليم.

- **v2.2.0 — القوائم الرسمية + استقرار + تحديث تلقائي (University app)**:
  - **M1 البيانات**: migration `0030_uni_official_rosters.sql` يستبدل اللاعبين بـ**81 لاعباً
    رسمياً** من `players_by_batch (1).xlsx` (B30 20 · B33 20 · B34 20 · B35 21؛
    GK 7 / DEF 25 / MID 25 / FWD 24) بأسعار محسوبة حسب المركز. حُذفت عمداً الفرق/النتائج/
    الانتقالات/الإحصاءات القديمة (كلها كانت مرتبطة بأسماء placeholder) — المباريات والجولات
    والأندية والمنشورات بقيت. فهرس فريد `(club_id, name, position)` يمنع تكرار الاسم داخل
    الدفعة/المركز.
  - **إصلاح `is_captain`**: `0031_uni_captain_null_fix.sql` صار يكتب
    `(p_captain is not null and player_id = p_captain)` بدل مقارنة تُنتج NULL؛ كان
    `uni_set_captain(null, null)` يفشل بـ NOT NULL (الخطأ الذي ظهر للمستخدم). التطبيق أيضاً
    يعيّن كابتن/نائباً تلقائياً عند الحفظ ولا يرسل armband فارغاً.
  - **عدم فقدان العمل**: مسودة التشكيلة تُحفظ تلقائياً في SharedPreferences وتُستعاد بعد إغلاق
    التطبيق أو تبديل التبويب؛ التحويلات المجهزة تبقى لأن الشِل صار
    `StatefulShellRoute.indexedStack` (كل تبويب محفوظ).
  - **السحب والإفلات**: تغذية بصرية متحركة (AnimatedScale/Container/Opacity، ظل للهدف الصالح،
    دوران خفيف للقطعة المرفوعة، AnimatedSwitcher للتبديل). أُصلح `feedbackOffset` الذي كان
    يزحزح نقطة الـhit-test فتفشل الإفلاتات.
  - **Home متجاوب**: الملعب يحسب حجم القميص من العرض **والارتفاع** (`availableHeight`) بحد أقصى
    150px بدل 118، ويصغر بتناسق على 320×568 (اختُبر)؛ صف البدلاء والعنوان يتقلصان بدل التجاوز.
  - **التحديث التلقائي**: خيارات في More (Auto-update / Keep me signed in / Check for updates /
    App version). فحص GitHub عبر `latest-release` عند كل فتح (`force`) مع **بنر مثبّت** أعلى كل
    التبويبات، وصفحة `/update` تنزّل APK وتتحقق من SHA-256 وتفتح المُثبِّت. الإغلاق يتذكر النسخة
    (`update_dismissed_version`).
  - **الجلسة**: مفتاح "Keep me signed in" يكتب `uni_remember_session`؛ عند الإقلاع مع false
    يُسجَّل الخروج محلياً قبل الراوتر، مع بقاء `autoRefreshToken`.
  - **حماية من أخطاء المستخدم**: تحقق من أرقام الإحصاءات (0..120 دقيقة، 0..10 أهداف/صناعة،
    كروت، شباك نظيفة ≥60 دقيقة)، نتائج المباريات (0..99 وعدد صحيح)، رقم الجولة برسالة خطأ،
    إعادة فحص الموعد قبل تأكيد الانتقالات، تعيين كابتن احتياطي، رسائل واضحة لكل أكواد RPC
    (تشكيلة/انتقالات/جلسة/اتصال)، وRetry في الدوري.
  - **الاختبارات**: +3 لملف الإعدادات، +2 لقياس 320×568، +4 pgTAP لإصلاح الكابتن، +6 pgTAP
    للقوائم الرسمية. الإجمالي: **148 Flutter** و**287 pgTAP**، `flutter analyze` نظيف.
  - **بناء ونشر**: `2.2.0` (versionCode 2035)، arm64 **22,287,891 بايت**،
    `app/build/uni-v2.2.0-arm64.apk` + `.sha256` (`b8d2bc2b…`). **نُشر GitHub release
    v2.2.0** (latest) مع الأصول، والبصمة المنشورة طابقت المحلية:
    `https://github.com/Mohammed262626/Fantasy-KL/releases/tag/v2.2.0`.
    `latest-release` يرجع 2.2.0 بالفعل (سيظهر البنر لمستخدمي 2.1.0).

- **خطوة 1/6 — الإعداد + الثيم + التوجيه + المصادقة (University app)**:
  - **مدخل منفصل**: `lib/uni_main.dart` + `lib/uni/`، حتى لا يُلمس تطبيق v1.9.0.
  - `uni/theme.dart`: ثيم داكن (خلفية `#080C0A`، أخضر ملعب، ليموني `#B9F227`)،
    خطوط SpaceGrotesk/JetBrainsMono المضمّنة، وأدوات `Uni.card/title/body/num`.
  - `uni/widgets.dart`: شعار، خلفية ملعب مرسومة، إطار صفحة، وبطاقة «قيد البناء».
  - `uni/splash_screen.dart`: شعار + فحص جلسة Supabase ثم `/login` أو `/`.
  - `uni/auth/auth_screen.dart`: دخول/تسجيل (بريد + كلمة مرور + اسم فريق)،
    `signUp` يخزّن `team_name` في `user_metadata` (الجداول في الخطوة 2)، ورسائل خطأ.
  - `uni/router.dart`: GoRouter + حارس جلسة. `/splash`, `/login`، وShellRoute
    بـ 5 تبويبات: `/`, `/leagues`, `/fixtures`, `/feed`, `/more`.
  - `uni/shell.dart`: شريط سفلي داكن بخمسة عناصر ومؤشر ليموني.
  - `uni/home/home_screen.dart`: رأس باسم الفريق + «Gameweek 1» + تحديث، وثلاثة
    تبويبات علوية (My Team / Points / Transfers) كإطارات جاهزة للخطوة 4.
  - `uni/leagues|fixtures|feed`: إطارات الشاشات (الخطوة 5). `uni/more`: ملف الحساب
    وتسجيل الخروج (فعّال) + صفوف القواعد/الإعدادات (الخطوة 5).
  - **بناء v0.1.0**: APK release arm64 بـ **20.5MB**، `versionCode=25` ليتثبّت فوق
    v1.9.0 (نفس applicationId). الملف: `app/build/uni-step1-0.1.0-arm64.apk`
    وبصمة `74da1abe…`. أمر البناء: `flutter build apk ... -t lib/uni_main.dart`.
  - اختبارات `test/uni_step1_test.dart` (3): تبديل دخول/تسجيل، إطار 320px، الشعار.
    **112 Flutter** إجمالاً و`flutter analyze` نظيف.

- **خطوة 2/6 — قاعدة البيانات + النماذج + بوابة الفريق (University app)**:
  - `supabase/migrations/0020_uni_core.sql`: عشر جداول `public.uni_*`
    (clubs, players, squads, squad_players, gameweeks, fixtures, player_stats,
    transfers, leagues, league_members) + فهارس (كابتن/نائب/ترتيب بدلاء فريد),
    RLS (ملكية الفريق، قراءة عامة، كتابة المدير عبر `app.is_admin()`)، وgrants.
  - **بذرة من البيانات الحية**: 4 أندية، 81 لاعباً (GK/DEF/MID/FWD)، جولتان،
    4 مباريات، ودوري عام افتراضي `UNI-2026`؛ الجولة الحالية = 1.
  - `lib/uni/models.dart`: UniClub/Player/Squad/SquadPlayer/Gameweek/Fixture/
    PlayerStats/Transfer/League/Member مع `fromJson` و`starters/bench/captain`.
  - `lib/uni/providers.dart`: مزوّدات Clubs/Players/Gameweeks/CurrentGW/Squad
    (join nested)/Fixtures/Stats/Transfers/Leagues/Memberships.
  - `lib/uni/squad/squad_screen.dart` + توجيه غير متزامن: أي مشترك بلا فريق
    يُحوَّل إلى `/squad`؛ وجود فريق يعيده إلى `/`. بوابة الفريق مؤقتة حتى خطوة 3.
  - اختبارات: `supabase/tests/uni_core_test.sql` (25 pgTAP) + `test/uni_models_test.dart`
    (5). الإجمالي: **117 Flutter، 193 pgTAP**، analyze نظيف. لا APK جديد في هذه الخطوة.

- **خطوة 3/6 — Squad Selection (University app)**:
  - `uni/squad/squad_screen.dart`: شاشة كاملة داكنة — ترويسة ببنك `£100.0m`
    وعدّاد `x/15`، ملعب معاينة 4-4-2 + 4 بدلاء، فلاتر مركز وخمسة أندية، وسوق
    لاعبين (قميص مرسوم + اسم + مركز + سعر + إضافة/إزالة).
  - القواعد مطبّقة عند اللمس: 2 GK / 5 DEF / 5 MID / 3 FWD، حد 3 لكل نادي،
    والميزانية ≤ 100.0m؛ زر «Confirm squad» معطّل حتى تكتمل 15 بالحصص.
  - **لا كابتن/نقاط/انتقالات** في هذه الشاشة كما في المواصفة.
  - `supabase/migrations/0021_uni_squad_rpc.sql`: `uni_create_squad(name, all,
    starters, bench)` يتحقق من كل القواعد ويكتب الفريق + 15 لاعباً (11 أساسي +
    4 بدلاء بترتيب 1..4، بلا C/V) في معاملة واحدة. لا فريق نصف مبني.
  - التوجيه: البوابة المؤقتة استُبدلت بالباني؛ بعد الحفظ يُبطَّل مزوّد الفريق
    ويُعاد التوجيه إلى `/`.
  - اختبارات: `uni_squad_rpc_test.sql` (19 pgTAP) و`test/uni_squad_test.dart` (4).
    الإجمالي: **121 Flutter، 212 pgTAP**، analyze نظيف. لم يُبنَ APK في هذه الخطوة.

- **خطوة 4/6 — Home بثلاثة تبويبات + ملعب موحّد (University app)**:
  - `uni/home/uni_pitch.dart`: **ودج ملعب واحد** لكل التبويبات — صفوف 4-4-2، 4 بدلاء
    بترتيب، C/V، ونجمة «أفضل قيمة»، وثلاثة أوضاع: خصم/نقاط/سعر.
  - **My Team** (`my_team_tab.dart`): خصم الجولة القادمة `B33 (H)` + شريط صعوبة
    3 ألوان (من متوسط أسعار لاعبي كل نادي)، بلا نقاط/أسعار. لمس اللاعب يفتح ورقة:
    Swap (نفس المركز فقط) / Make captain / Make vice / Player info. القفل بعد المهلة.
  - **Points** (`points_tab.dart`): فقاعتا «نقاط الجولة» و«الانتقالات»، ملعب للقراءة
    فقط، الكابتن ×2، ورسالة إن لم تُنشر جولة.
  - **Transfers** (`transfers_tab.dart`): سعر + تغيّر (+0.1/-0.1 ألوان)، ورقة تبديل
    بمنتقي نفس المركز (فلتر أندية، ميزانية، حد 3/نادي)، قائمة انتقالات مجهزة، ولوحة
    Free/Cost ×4/Bank/Deadline مع تعطيل كامل بعد المهلة.
  - `0022_uni_home_rpc.sql`: `uni_set_lineup` (4-4-2 + ترتيب بدلاء + إسقاط C/V من
    البدلاء)، `uni_set_captain`، و`uni_apply_transfers` (مركز/حد نادي/ميزانية/hits،
    معاملة واحدة)، + عمود `price_change` وقفل المهلة.
  - اختبارات: `uni_home_rpc_test.sql` (24 pgTAP) و`test/uni_home_test.dart` (4).
    الإجمالي: **125 Flutter، 236 pgTAP**، analyze نظيف. لم يُبنَ APK.

- **خطوة 5/6 — Leagues/Fixtures/Feed/More (University app)**:
  - `0023_uni_social.sql`: جدول `uni_posts` (قراءة للجميع، كتابة للمدير)،
    `uni_create_league` (دوري + عضوية المؤسس بمعاملة)، `uni_join_league` بالكود
    (idempotent)، `uni_league_standings` (ترتيب + نقاط الجولة + المجموع)،
    و`uni_is_admin` جسر إلى `app.is_admin()`. بذرة منشور ترحيبي.
  - **Leagues**: تبويبا Private/Public، أزرار Create/Join، كود تلقائي 6 أحرف
    يُعرض بعد الإنشاء، بطاقة دوري تُظهر رتبتي/نقاطي، ومسار `/leagues/:id`
    بجدول (المركز/الفريق/GW/المجموع) مع تمييز فريقي.
  - **Fixtures**: منتقي جولة بالأسهم + تجميع المباريات بالتاريخ، قميص/اسم كل نادي،
    النتيجة النهائية أو الوقت (PP للمؤجلة).
  - **Feed**: منشورات المدير (نص + صورة اختيارية) مع PINNED، قراءة فقط.
  - **More**: الملف (فريق/بريد/ADMIN)، ورقة القواعد الكاملة (تسجيل/أهداف/شباك/كروت/
    كابتن/تبديل تلقائي/مهلة)، ورقة الإعدادات، الخروج، ورابط Admin Panel (خطوة 6).
  - اختبارات: `uni_social_test.sql` (19 pgTAP) + `test/uni_social_screens_test.dart`
    (5). الإجمالي: **130 Flutter، 255 pgTAP**، analyze نظيف. لم يُبنَ APK.

- **خطوة 6/6 — Admin Panel + احتساب النقاط (University app)**:
  - `0024_uni_scoring.sql`: جدول `uni_squad_results` (base/hit/total/auto-subs
    لكل فريق/جولة)، `uni_autosub_legal` (حماية تشكيل 3-5 DEF / 2-5 MID / 1-3 FWD)،
    و`uni_calculate_gameweek` الذي:
    - يحسب نقاط كل لاعب (دقائق 1/2، أهداف 6/6/5/4، صناعة 3، شباك 4/4/1،
      أصفر -1، أحمر -3).
    - يطبّق **التبديل التلقائي** بالترتيب لأول بديل صالح، والكابتن ×2 (والنائب
      إذا لعب الكابتن 0 دقيقة)، ويطرح خصومات الانتقالات.
    - يخزّن النتائج، يغلق الجولة، يفتح التالية، ويمنح +1 انتقال مجاني (حد 5).
    - `uni_league_standings` صار يقرأ النتائج المخزنة بدل التشكيلة الحالية.
  - `uni/admin/`: بوابة أدمن + 5 أقسام: Players (إضافة/تعديل لاعب وسعر ونشاط)،
    GWs (إنشاء بموعد/وقت + Set current)، Fixtures (إضافة/حذف + منتقي جولة)،
    Stats (إدخال دقائق/أهداف/صناعة/شباك/كروت لكل لاعب + زر Calculate مع تأكيد)،
    Feed (نشر/حذف منشورات، تثبيت). رابط Admin Panel في More يفتح `/admin`.
  - اختبارات: `uni_scoring_test.sql` (12 pgTAP: صلاحيات، تسجيل، كابتن، تبديل
    تلقائي GK+MID، خصم 4، فتح الجولة، منع إعادة الحساب) + `test/uni_admin_test.dart`
    (4). الإجمالي: **134 Flutter، 268 pgTAP**، analyze نظيف.

  - **بناء v2.0.0**: `2.0.0+31` (build number أعلى من 0.2.0+25)، بناء full
    (600s، APK **21.7MB** / 21,697,195 بايت) في
    `app/build/uni-v2.0.0-arm64.apk` مع `.sha256`
    (`0e3a2a9d…`). **نُشر GitHub release v2.0.0** (latest) مع APK + `.sha256`:
    `https://github.com/Mohammed262626/Fantasy-KL/releases/tag/v2.0.0`
    — تنبيه: لأنه latest وبنفس applicationId، سيقترحه مُحدِّث التطبيق القديم كتحديث
    ويستبدله. (البصمة المنشورة طابقت المحلية.)

  - **تعديلات اختيار التشكيلة (بعد v2.0.0)**:
    - الملعب صار يعرض كل الـ15 لاعباً في صفوف المراكز (2 GK / 5 DEF / 5 MID / 3 FWD)
      بدون شريط بدلاء — الحارس مع الحارس وكل مركز في صف. تقسيم starters/bench
      (1-4-4-2 + بديل لكل مركز) يُشتق داخلياً من أول اختيارات كل مركز ويُرسل للـRPC
      كما هو، فلا يتغيّر منطق النقاط أو التبديل التلقائي.
    - **حد اللاعبين من النادي: 3 → 4**: الواجهة (`_maxPerClub` في شاشة التشكيلة،
      و`counts >= 4` في التبادل)، وmigration جديد
      `0025_uni_four_per_club.sql` يعيد تعريف `uni_create_squad` و
      `uni_apply_transfers` برسالة `max_4_per_club` (الرسالة القديمة `max_3_per_club`
      ما زالت تُترجم في التطبيق للتوافق مع نسخ مثبّتة).
    - اختبارات محدّثة: `uni_squad_test` (أربعة من نادٍ مسموح والخامس مرفوض)،
      `uni_squad_rpc_test` (خمسة مرفوضون + فريق u2 بأربعة من نادٍ)،
      `uni_home_rpc_test` (الخامس مرفوض عبر صفقة مزدوجة + قبول الرابع).
    - النتائج: `flutter analyze` نظيف، **134 Flutter**، **271 pgTAP** ناجح.
      migration 0025 مطبّق على قاعدة 54322.
    - **بناء ونشر v2.0.1**: `2.0.1+32`، arm64 **21,697,143 بايت**،
      `app/build/uni-v2.0.1-arm64.apk` + `.sha256`
      (`9ba2ecbd…`). release منشور وlatest:
      `https://github.com/Mohammed262626/Fantasy-KL/releases/tag/v2.0.1` —
      بصمة المنشور طابقت المحلية. (pubspec بقي 1.9.0+24 للتطبيق القديم؛
      رقم الجامعة يُمرَّر عبر `--build-name/--build-number`.)

- **تعميم تصميم FFM على الشاشات (بعد v1.8.1)**:
  - `design/ffm_theme.dart`: مصدر واحد لألوان الألواح (`plate/band/panel`)، ألوان
    الحالة، تدرّج أقمصة الفرق، وخطوط `title/label/num` — كي تتكلم كل الشاشات لغة واحدة.
  - `design/ffm_player_plate.dart`: بطاقة لاعب أفقية (قميص مرسوم + شارة صورة + صفيحة
    اسم + شريحة مركز/دفعة + شريط حالة رفيع)، مستعملة في سوق الانتقالات والتبديلات.
  - `features/fixtures/ffm_match_card.dart`: تذكرة مباراة داكنة (طرفا المباراة،
    النتيجة/ضد، التوقيت، الملعب، شريط حالة) بدل تذكرة الورق القديمة.
  - **التبادل**: `_marketTable/_marketRow/_pendingCard/_pendingPlayerRow/_statsRibbon/_filters`
    صارت ألواحاً داكنة بنفس نمط البناء؛ السعر/النقاط/المباراة القادمة في أعمدة ثابتة.
  - **الترتيب**: بطاقة متصدر الجولة + جدول الترتيب + إشعار الدوري صارت داكنة؛
    توهّج/شريط سفلي أخضر لصفك، ذهبي للمتصدر، وسهم حركة ▲/▼.
  - **المباريات**: بطاقات المباريات + منتقي الجولة + الأسهم بنمط FFM.
  - اختبارات جديدة `test/ffm_components_test.dart` (6): البطاقتان عند 320px،
    حالة اللاعب غير المتاح، شارة C، النتيجة الكاملة، والمؤجلة.
  - المتبقي: **109 Flutter** (كانت 103) و`flutter analyze` نظيف. لا تغيير في pgTAP.
  - **إصدار v1.9.0**: `1.9.0+24` (`d75dfb6`)، بناء full (634s، APK 23.1MB)،
    وrelease على GitHub مع `.sha256` مطابق
    (`f456c1c6…` — https://github.com/Mohammed262626/Fantasy-KL/releases/tag/v1.9.0).

- **شاشة بناء الفريق الأولى (v1.8.x، مفهوم FFM)**:
  - `features/pitch/squad_builder_screen.dart`: مسار `/build-squad` كامل الشاشة بعد
    إنشاء الفريق أو من زر «ابدأ البناء» في الملعب. الملعب مرسوم بـ 11 خانة أساسية
    (4-4-2) + 4 بدلاء (GK/DEF/MID/FWD) = حصص 2/5/5/3 بالضبط، فمن المستحيل أن يقع
    لاعب في صف خطأ.
  - `ffm_player_tile.dart`: قميص مرسوم + صفيحة اسم + شريط سعر + شريط حالة + شارة
    C/V + صورة صغيرة، بألوان ثابتة (أسود/أبيض) لأن الملعب أخضر دائماً.
  - `squad_builder_picker.dart`: سوق مقفول على المركز، يعرض تبقّي الميزانية و«الدفعة
    مكتملة» و«الميزانية» قبل اللمس، بنفس قواعد `selection_rules`.
  - الاختيار محلي بالكامل (يمكن التراجع) ثم «تأكيد الفريق» يستدعي RPC واحد.
  - ملخص بنك/منفق/عدد + موعد نهائي، وزر «تلقائي» يملأ الخانات مع حجز أرخص سعر
    للخانات المتبقية.
- **`0019_squad_build_rpc.sql`**: `app.create_squad(p_player_ids, p_starters,
  p_bench, p_captain, p_vice)` يتحقق من 15 لاعباً/التكرار/الحصص/حد الدفعة 4/الميزانية/
  الإتاحة، ويكتب `squad_players` + الـ lineup في معاملة واحدة عبر
  `validate_and_save_lineup`؛ أي فشل لا يترك فريقاً نصف مبني. وواجهة
  `public.create_squad` + grant. طُبّقت على 54322.
- **تدقيق اختيار التشكيلة أول مرة (أخطاء أُصلحت)**:
  - **الاختيار الأول كان يقفز لخانة الحارس**: `_hydrateLineup` لم تكن تُستدعى إلا
    عند وجود لاعبين، فيُستدعى `_fillDefault` بعد أول اختيار ويضع اللاعب في slot 0.
    صار التهيئة تحدث بمجرد وجود entry (ولو الفريق فارغ).
  - **لا يمكن التراجع**: `canRemove` كان `length > 15` (مستحيل) فكان تصحيح خطأ
    يكلف انتقالاً. صار متاحاً ما دام لا توجد تشكيلة محفوظة.
  - **البنك في المنتقي كان ثابتاً £100m**: صار يعرض المتبقي الفعلي.
  - المنتقي القديم كان يضيف للسيرفر فوراً؛ الجديد يجمّع محلياً ويؤكد دفعة واحدة.
- **اختبارات**: `test/squad_builder_test.dart` (7) و`tests/squad_build_test.sql` (18).
  المجموع: **103 Flutter** + **168 pgTAP**، `flutter analyze` نظيف.
- **إصدار v1.8.1**: `1.8.1+23`، commit `f4ccad4` مدفوع، بناء full (658s،
  APK 23.1MB) وrelease على GitHub مع `.sha256`
  (`https://github.com/Mohammed262626/Fantasy-KL/releases/tag/v1.8.1`).

- **حد الدفعة صار 4 (سيرفر + تطبيق)**:
  - `0018_max4_per_batch.sql`: أُعيد إنشاء `app.squad_add_player` و`app.apply_transfers`
    من التعريف المنشور حرفياً مع تغيير الحد فقط (`> 4` / `>= 4`) ورمز الخطأ إلى
    `max_4_per_batch` (بقي `max_3_per_team` كمرادف في خريطة أخطاء التطبيق للتوافق).
  - التطبيق: `kClubLimit = 4`، رسالة الخطأ «٤ لاعبين كحد أقصى من كل دفعة»، ونص القواعد.
  - اختبارات: pgTAP 150 ناجحة (أُضيف لاعب خامس للدفعة الأولى في الـ seed للتحقق من
    الرفض، وضُبطت اختبارات الانتقالات التي كانت تبيع لاعباً من نفس الدفعة).
- **«فريقي» كتطبيق FPL + دورة حياة اللاعب + أنيميشن (v1.7.1)**:
  - شاشة التشكيلة صارت عرضين: «الملعب» (اللوحة) و«القائمة» (صفوف FPL: مجموعات
    المراكز، شارة الدفعة، الاسم، السعر، نقاط الموسم، المباراة القادمة، الكابتن C،
    البدلاء، وشريط ملخص نقاط/قيمة/بنك/انتقالات). أُزيل تبويب الانتقالات المدمج
    (كان يكرر الشاشة المستقلة) وتبويب النقاط (انتقل للملخص).
  - **القائمة لم تكن تختفي**: `onPicked` كان يعيد `setState` بدل `pop`. الآن: نجاح
    → إغلاق، فشل → بقاء مع سبب مكتوب داخل الورقة + شريط تقدم + دوّار على الصف.
    العقد واحد للإضافة والتبديل (`Future<String?>` = null يعني نجاح).
  - أنيميشن: كل خانة داخل `AnimatedSwitcher` (180ms fade+scale) لإضافة/حذف/تبديل،
    وعلامة حبر برتقالية 900ms على القطعة التي تغيّرت.
  - إصلاح تجاوز في ورقة المنتقي (صف العدّادات صار `Wrap`).
  - اختبارات 93 (جديدة: مجموعات قائمة الفريق، إغلاق المنتقي عند النجاح، بقاؤه مع
    سبب الرفض).
- **حذف الدفعة 31 وإعادة بناء جدول المباريات**:
  - B31 حُذفت مع لاعبيه (حُذفت مباراة كانت تشمله أولاً). المتبقي **4 دفعات**:
    B30 (20 لاعباً)، B33 (21 — منها لاعب متقاعد)، B34 (20)، B35 (20).
  - جدول جديد من 4 فرق، مباراتان كل جولة على «ملعب جامعة كسلا»:
    الجولة 1: B30 × B33 (8 ديسمبر 22:34) و B34 × B35 (9 ديسمبر 00:34).
    الجولة 2: B30 × B34 (15 ديسمبر) و B35 × B33 (16 ديسمبر).
  - نسخة احتياطية: `backups/app_before_b31_*.sql`.
- **إعادة ضبط الموسم (بيانات)**:
  - الجولة 1 صارت الجولة المفتوحة: `deadline_at` = الآن + 3 أيام، `is_published=false`،
    والعنوان «الجولة الأولى» → سوق الانتقالات مفتوح (`openGameweekProvider` يعتمد
    على deadline مستقبلي). الجولة 2 بعده بأسبوع (deadline +10 أيام).
  - **حُذفت الدفعة 29 والدفعة 32** مع لاعبيهما (حُذفت أولاً 4 مباريات كانت تشملهما،
    لأن `fixtures` يشير إلى `real_teams` بدون cascade). المتبقي: B30 (20)، B31 (15)،
    B33 (21)، B34 (20)، B35 (20). تبقّت مباراة واحدة في كل جولة بعد الحذف —
    تحتاج إعادة جدولة.
  - `0017_open_gameweek_join.sql`: `create_my_entry` كان يسجّل `joined_gw = max(number)`
    (أي 2) فيفقد المندوب الجولة الأولى؛ صار يسجّل رقم **الجولة المفتوحة**.
  - نسخة احتياطية قبل التغيير: `backups/app_before_reset_20261204_2233.sql`.
- **تحديث من داخل التطبيق + إصلاح إشعارات التحديث (v1.7.0)**:
  - `features/update/update_screen.dart` + `core/update_downloader.dart`: تنزيل
    APK ببث مع تقدم/سرعة/إلغاء، تحقق من الحجم وبصمة SHA-256 (إن نُشرت)، ثم
    تثبيت عبر `open_filex` مع فتح إعدادات «مصادر غير معروفة» عند الحاجة.
  - `AppRelease.assets` + `apkAsset` (يفضّل arm64)، و`latest-release` يمرر
    الأصول، وTTL صار 20 دقيقة.
  - `tool/release.sh` يبني وينشر APK + `.sha256` معاً.
  - **إشعارات**: تسجيل «أُرسل» صار بعد نجاح العرض فقط (كان يُسجَّل قبل العرض،
    فإشعار واحد ساقط بلا إذن يمنع كل التحديثات اللاحقة)، مع `payload` يفتح
    `/update` و`/standings`، وربط الضغط في `push_banner`.
  - اختبارات: 90 (جديدة: تحليل الأصول، اختيار APK، تقدم التحميل، كاش الأصول).
- **إصلاح حقيقي للشاشة السوداء عند إنشاء الفريق (v1.6.5)**:
  - السبب: `nameCtrl.dispose()` كان يُنفَّذ فور إرجاع `showDialog` بينما نافذة
    الحوار ما زالت في حركة الإغلاق → `TextEditingController used after being
    disposed` داخل مسار الإغلاق → الشاشة تُفرَّغ.
  - الحل: `CreateTeamDialog` (StatefulWidget في `core/paper_dialog.dart`) يملك
    المتحكّم ويُحرّره في `dispose` الخاص به، ويُرجع اسم الفريق عبر
    `showDialog<String>`.
  - **إثبات**: أعدت الكود القديم مؤقتاً → الاختبار الجديد فشل فعلاً بالرسالة
    «used after being disposed»، ثم أعيد الإصلاح ونجح. الاختبارات: إلغاء +
    إرسال + فريق بصفر لاعبين (84 اختباراً).
- **إصلاح «الشاشة تصبح سوداء» عند إنشاء فريق (v1.6.4)**:
  - نافذة الإنشاء كانت تستخدم `K.surface` (الورق الليلي شبه الأسود) → صارت
    `PaperDialog`/`PaperField`/`PaperDialogAction` في `core/paper_dialog.dart`
    (لوح ورقي أفتح من الصفحة بحدّ حبري 2px وحقل بلون الورق).
  - أثناء إنشاء الفريق: زر معطّل + مؤشر تحميل + «جاري تجهيز فريقك…» ثم رسالة
    نجاح، ورسالة خطأ السيرفر عند الفشل — بدل تجمّد الشاشة.
  - اختبار جديد `create_entry_test.dart`: يضخ شاشة التشكيلة بدون فريق، يفتح
    النافذة، ويتأكد أن لونها أفتح من الصفحة في الوضع الليلي، ثم يتأكد أن فريقاً
    بصفر لاعبين يرسم بدون استثناء. كشف الاختبار **تجاوز 0.6px** في شريط
    `kamsa_top_bar` (صف «KaMSA Fantasy» + شارة الجولة) → صار `Flexible` مع
    ellipsis.
- **قوائم الدفعات 33/34/35 + تصفير الدوري**:
  - `0016_rosters_33_34_35.sql`: نفس أسلوب B30 (إعادة تسمية في المكان). النتائج:
    B33 = 20 متاحاً (1 حارس + 1 متقاعد مملوك سابقاً)، B34 = 20، B35 = 20.
  - **خطأ أصلحته أثناء التنفيذ**: دالة التقاعد كانت تعيد اختيار نفس الصف بعد وسمه
    `unavailable` → حلقة لا نهائية؛ أوقفت الـ migration (rolled back تلقائياً)
    وأصلحت الدالة لتأخذ لقطة ids أولاً. الـ migration أعيد تطبيقها بنجاح.
  - **تصفير الدوري**: `delete from app.entries` (6 فرق) → حُذف cascading:
    90 صف squad، 7 تشكيلات، 105 خانة، 6 انتقالات، 6 نتائج جولة. الحسابات
    (7 profiles) واللاعبون والإحصاءات والجولات بقيت. نسخة احتياطية:
    `backups/app_before_rosters_20261204_2011.sql`.
  - ⚠️ B35 فيه حارس واحد فقط (ابوبكر موسى) حسب القائمة المرسلة.
- **قائمة دفعة 30 الحقيقية** (migrations `0014_b30_roster.sql` + `0015_b30_mid_fix.sql`):
  19 لاعباً + لاعب بديل متقاعد. أُعيدت تسمية الصفوف الموجودة في مكانها بدل حذفها،
  لأن 3 لاعبين مملوكون (حارس + مدافع + وسط). في `0014` اختير «الوسط الزائد» حسب
  تاريخ الإنشاء فوقع على اللاعب المملوك، فصحّحت `0015` الأمر بمبادلة الهوية بين
  الصفوف — الآن: علاء الدين الخليفة (6 مندوبين)، حسن عجورة (6)، تاج السر (1).
  الصف القديم «أنس صالح» بقي `unavailable` بدون أصحاب (لأجل الإحصاءات القديمة).
  الأسعار على نطاقات المراكز (خيار C): حراس 4.0–4.5، دفاع 4.5–6.0، وسط 5.0–7.0،
  هجوم 6.0–10.0. تحقق: 149 اختبار pgTAP + 80 Flutter ناجحة.
- **إصلاح الإشعارات (v1.6.1)** — لم تكن تصل أبداً لسببين حقيقيين:
  1. **`ref.listen` في Riverpod 3 لا يُطلق للقيمة الحالية**، فقط للتغيّرات اللاحقة.
     لذلك لم يُجدَّل أي تذكير ولم تُعرض نتيجة الجولة عند فتح التطبيق. الحل:
     `_primeCurrentState()` تقرأ القيم الحالية مرة عند الإقلاع (مع بقاء الـ listen
     للتغيّرات اللاحقة).
  2. **إذن الإشعارات لم يُطلب تلقائياً**: على أندرويد 13+ كل إشعار بلا إذن يُسقط
     بصمت. الآن يُطلب مرة واحدة بعد الدخول (`ensurePermission`).
  - زر **«جرّب التنبيه»** في شاشة الحساب يطلق إشعاراً فورياً للتحقق، وسطر حالة
    يوضح إن كان الإذن مفعّلاً وهل الدفع من السيرفر نشط.
  - كل الأخطاء صارت تُسجَّل (`debugPrint`) بدل `catch (_) {}` الأعمى.
- **زي الدفعة ورقمها + صور اللاعبين (v1.6.0)**: قميص بلون الدفعة ورقمها،
  `core/player_avatar.dart` بصورة مخزّنة في كاش القرص وصورة افتراضية (لون الدفعة
  + أحرف الاسم) لكل لاعب، حقل «رابط الصورة» في لوحة الإدارة، وmigration
  `0013_player_photos.sql` مطبّق.

- **زي الدفعة ورقمها (v1.6.0)**: قميص كل لاعب في الملعب بلون دفعته من العائلة
  الترابية، ومطبوع عليه **رقم الدفعة** (29، 30…) بخط لوحة النتائج، مع بقاء
  شارة الكابتن/البديل واسم اللاعب وسعره.
- **صورة اللاعب مع كاش** (`core/player_avatar.dart`):
  - الصورة تُجلب مرة واحدة وتُخزَّن في **كاش القرص** (`cached_network_image`)،
    فلا تُحمّل من جديد عند كل دخول للتبويب.
  - بدون رابط صورة — أو أثناء التحميل أو عند فشله — تظهر **صورة افتراضية**:
    دائرة بلون الدفعة + أحرف اسم اللاعب + رسم قميص خفيف. أي أن كل لاعب له صورة الآن.
  - تظهر في: قميص الملعب (رأس صغير)، ورقة اللاعب عند الضغط، ومعاينة في لوحة الإدارة.
- **قاعدة البيانات**: migration `0013_player_photos.sql` (تثبيت عمود `photo_url`
  الموجود أصلاً + توثيق العقد) — مطبّقة على القاعدة الحالية.
- **لوحة الإدارة**: حقل «رابط الصورة» في نموذج اللاعب مع معاينة مباشرة (والصورة
  الافتراضية تظهر فوراً عند ترك الحقل فارغاً).
- **الحساب**: `FPlayer.photoUrl` و`playersProvider` يقرأ `photo_url`.

- **تنقّل سلس بين التبويبات (v1.5.1)**: كل مسارات الشِل تستخدم `CustomTransitionPage`
  (تلاشي + ارتفاع 6px خلال 190ms)، ومؤشر التبويب السفلي صار متحركاً (لون وسُمك
  الخط وشريط البرتقالي ينمو) بدل القطع الحاد.
- **منطق اللعبة الحقيقي المضاف**:
  - `rankMoveProvider`: يحسب ترتيبك قبل آخر جولة منشورة (بطرح نقاط الجولة من
    مجموع كل مندوب) ويقارنه بترتيبك الحالي → سهم ▲/▼ في الرئيسية وفي صفك بالترتيب.
  - `gwAverageProvider` ظهر مجدداً في شريط إحصاءات الرئيسية كفرق «+N عن المعدل»
    (أخضر فوق المعدل، برتقالي تحته) مثل FPL.
  - شارة توفّر اللاعب (`!` حمراء) على قميصه في الملعب عند الإصابة/الإيقاف،
    بجانب التفصيل الموجود في ورقة اللاعب.

- **الوضع الليلي «ليل كسلا»** (v1.5.0): نفس الهوية الورقية بألوان ليلية دافئة
  (`#17130E` خلفية، حبر كريمي، نفس الأخضر/البرتقالي) — لا كحلي ولا توهج.
  - `paper_theme.dart`: `P` صار يحلّ اللوحة من `Brightness` (`P.apply`) بدل ثوابت،
    فكل الشاشات تتبع الثيم تلقائياً؛ و`theme.dart` (توكنز K) يفوّض إلى `P`.
  - `core/theme_mode.dart`: مزوّد `themeModeProvider` (نظام/نهاري/ليلي) محفوظ في
    SharedPreferences، وزر تبديل في شاشة الحساب.
  - `app.dart`: ثيم واحد يبنى حسب الوضع الفعلي، مع إعادة تطبيق اللوحة في `builder`.
  - إزالة `const` عن كل ويدجت تقرأ `P` (وإلا ما كانت لتُعاد بناؤها عند التبديل).
- **كاش**: أُزيل `autoDispose` عن `lineupDraftProvider` و`squadProvider` فلا تُفقد
  البيانات عند تبديل التبويبات، و`squadProvider` يبقى بثّاً حقيقياً يتحدّث من القاعدة.
- **السحب للتحديث**: `core/paper_refresh.dart` + `PaperRefresh` مضاف للرئيسية
  والتشكيلة والانتقالات والترتيب والمباريات؛ يسحب فيُبطل المزوّدات المشتركة
  ويتابع التحديث في الخلفية مع إبقاء المعروض.

- **إصلاح الشاشة الفارغة (v1.3.1)**: كان العدّاد يستخدم `OverflowBox` داخل `ListView`
  (ارتفاع غير محدود) → انهيار التخطيط في release. استُبدل بـ `Transform.translate`
  + `FittedBox` للأرقام، وأُضيف `test/home_screen_test.dart` (3 اختبارات بخطوط حقيقية).
- **تعميم الهوية على كل الشاشات (v1.4.0)**:
  - `theme.dart`: إعادة خريطة `K` إلى الورق (canvas ورق، navy/row = درجات ورقية،
    النص أسود دافئ، الأكسنت أخضر/برتقالي)، ثيم فاتح + Tajawal، حدود حبرية 1.6px.
  - `kamsa_top_bar.dart` و`kamsa_segments.dart`: ورق + أيقونات مرسومة.
  - استبدال ~50 موضع `Colors.white` بنص حبري في التشكيلة/الانتقالات/الترتيب
    (بقيت الأبيض فقط خطوط الملعب المرسومة على العشب)، وتحويل كل الألوان الكحلية
    الثابتة (79 موضعاً) إلى توكنز ورقية.
  - ألوان أطقم الدفعات في الملعب صارت من نفس العائلة الترابية.
  - `ErrorWidget.builder` في release يعرض نص الخطأ بدل شاشة فارغة (تشخيصي).
- **شاشة المباريات الحقيقية**: `features/fixtures/fixtures_screen.dart` + ويدجت
  التذكرة المشترك `core/match_ticket.dart`، مع تنقّل بين الجولات وحالة فارغة؛
  لم تعد Placeholder.
- **إعادة تصميم الرئيسية بهوية «ورق كسلا»** (`app/lib/core/paper_theme.dart`):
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

- **Group A — Global + Home labels + My Team (university app)**:
  - **قفل الاتجاه**: `SystemChrome.setPreferredOrientations` (portraitUp/Down) في
    `uni_main.dart` + `android:screenOrientation="portrait"` في AndroidManifest.
    لا مجلد iOS في المشروع، فلم يُضف `Info.plist`.
  - **تجاوب**: `UniApp.builder` يوسّط المحتوى بعرض أقصى 700px على الشاشات >600px.
  - **الملعب**: أبعاد القميص والخط والشرائط تُشتق من عرض `LayoutBuilder` (لا مقاسات
    ثابتة)؛ الصفوف دائماً GK→DEF→MID→FWD، وحلقة تلوين العشب تحمي من height=0.
  - **التسمية**: تحت كل قميص `(POS) Name` بمراكز GK/DEF/MID/FWD فقط.
  - **ترتيب ثابت**: migration `0026_uni_lineup_slots.sql` يضيف عمود `slot` إلى
    `uni_squad_players` (فريد وقابل للتأجيل)، وخلفية/إنشاء/تبديلات تكتبه، والقراءة
    تُرتّب حسب slot. صفوف البدلاء دائماً GK→DEF→MID→FWD.
  - **تشكيل مرن**: `uni_set_lineup` يقبل 1 GK / 3-5 DEF / 2-5 MID / 1-3 FWD
    وبدلاء بأي تركيبة (متوافق مع `uni_autosub_legal`)، بدل 1-4-4-2 الصارم.
  - **My Team**: سحب وإفلات بـ`LongPressDraggable`+`DragTarget` (بدل قائمة
    التبديل)، تمييز الأهداف الصالحة وتعتيم غيرها، رفض غير الصالح بـsnackbar
    «Invalid formation»، إعادة ترتيب البدلاء تلقائياً، منيو C/V بالنقر (لا يتساويان)،
    وزر «Save lineup» يظهر فقط عند تغييرات غير محفوظة (معطّل عند انتهاء الموعد)
    وتُحفظ التغييرات دفعة واحدة عبر `uni_set_lineup` ثم `uni_set_captain`.
  - **اختبارات**: `uni_home_test` صار 9 (تسمية، منيو، C/V مؤقت، سحب فعلي، 320px
    للتبويبات الثلاثة)، `uni_home_rpc_test` يغطي التشكيل المرن والـslots.
    الإجمالي: **139 Flutter، 274 pgTAP**، analyze نظيف. لم يُنشر إصدار جديد.


- **Group B — Points + Transfers (university app)**:
  - **Points**: اختيار الجولة (سابق/تالي + Gameweek N، الافتراضي آخر جولة منتهية),
    بطاقة ملخص (نقاط الجولة، المتوسط، الأعلى، عدد التبديلات، التكلفة)، نفس الملعب
    مع نقاط كل لاعب، كابتن x2 مع شارة C، نقاط البدلاء باهتة وغير محسوبة، ونافذة
    تفاصيل (دقائق/أهداف/صناعة/شباك/كروت/الإجمالي). إن لم تنتهِ الجولة:
    «Points will appear after the matches».
  - **Backend**: `0027_uni_public_read_models.sql` يضيف `uni_gw_summary` (متوسط
    وأعلى نقاط لكل مدير) و`uni_player_ownership` (نسبة الاختيار) كـsecurity definer
    لأن RLS يخفي نتائج/تشكيلات الآخرين.
  - **Transfers**: نفس الملعب لكن 15 لاعباً كاملين 2/5/5/3 بلا مقاعد (كل شيء في
    العرض)، السعر والتغيّر تحت كل لاعب، شريط سفلي (Free/Cost/Bank/Deadline) وزر
    تأكيد، وقائمة التبديلات المؤقتة مع إزالة (x).
  - **شاشة الاستبدال الكاملة** (`replacement_screen.dart`): بحث بالاسم، مراكز
    (All/GK/DEF/MID/FWD)، دفعات متعددة (30/33/34/35)، شريط سعر، وترتيب (سعر،
    نقاط، أهداف، صناعة، شباك، فورم آخر جولة، نسبة اختيار)، صف يعرض الاسم/الدفعة/
    المركز/السعر/النقاط/الأهداف/الصناعة، تعطيل المملوك/المركز الخاطئ/تجاوز الميزانية/
    تجاوز 4 لكل دفعة مع سبب، و«Reset filters».
  - **اختبارات**: 142 Flutter (Points selector+breakdown، فتح شاشة الاستبدال،
    عرض 320px للاستبدال) و274 pgTAP، analyze نظيف. لم يُبنَ APK.


- **Group C — Leagues + More (university app)**:
  - **Backend**: `0028_uni_auto_leagues.sql` — `uni_general_standings()` (كل الفرق)
    و`uni_batch_standings(p_batch)` (حسب `app.profiles.batch`)، مع rank_change
    (مقارنة ترتيب ما قبل آخر جولة) من `uni_squad_results`. لا حاجة لصفوف عضوية:
    الاشتراك تلقائي للجميع أو للدفعة.
  - **Leagues**: شاشتان (General / My Batch · رقم الدفعة) بجدول واحد فقط
    (الرتبة، سهم التغيّر، الفريق، نقاط الجولة، الإجمالي)، إبراز صفي، وسحب للتحديث.
    حُذف الإنشاء/الانضمام بالكود والنصوص الطويلة. `/leagues/:id` القديم بقي غير
    مربوط من الواجهة.
  - **More**: حُذف Settings نهائياً؛ بقي Profile (اسم الفريق، البريد، شارة الدفعة)،
    Rules، Logout، وAdmin Panel للأدمن. مزوّد `uniProfileProvider` يقرأ
    `public.profiles` (عرض فوق `app.profiles`).
  - **اختبارات**: 142 Flutter و274 pgTAP، analyze نظيف. لم يُبنَ APK.


- **Group D — Admin Panel (university app)**:
  - **Players**: فلاتر مراكز/دفعات متعددة + بحث + عدّاد «X of Y»؛ إضافة/تعديل/حذف
    بتأكيد؛ حقل الدفعة (club) والسعر والحالة؛ فحص تكرار (اسم+دفعة+مركز) قبل الحفظ؛
    شبكة عمودين عند عرض الجهاز >700.
  - **GWs**: إنشاء/تعديل (رقم + موعد)، حذف بتأكيد يحذف البيانات مع تحذير عند وجود
    مباريات/إحصاءات، Set current، Mark finished/Reopen، Lock/Unlock transfers
    (عمود جديد `transfers_locked` في 0029 و`uni_assert_editable` يحترمه)، وشارات
    UPCOMING/CURRENT/FINISHED/LOCKED.
  - **Fixtures**: إنشاء/تعديل (GW + دفعتا البداية/النهاية + موعد + ملعب + حالة)،
    إدخال النتيجة، حذف بتأكيد، فلترة بالجولة وبالدفعة، وتجميع القائمة بالتاريخ
    (عمودان عند العرض الواسع).
  - **Stats**: فلاتر المباراة (تُظهر لاعبي الفريقين فقط)، الدفعة، المركز، البحث،
    وجود/غياب الإحصاءات؛ عدّاد «X/Y entered»؛ نموذج لكل لاعب؛ زر Calculate مثبّت
    أسفل مع تأكيد، و**إعادة الحساب آمنة (idempotent)**: `uni_calculate_gameweek`
    يعيد الكتابة upsert دون إعادة فتح الجولة أو منح تبديل مجاني ثانٍ.
  - **Feed**: تعديل المنشور + تثبيت/إلغاء تثبيت + حذف بتأكيد.
  - **اختبارات**: 143 Flutter (بما فيها كل الأقسام عند 320px) و277 pgTAP،
    وanalyze نظيف.
  - **بناء نهائي v2.1.0**: `2.1.0+34`، arm64 **21,959,407 بايت**،
    `app/build/uni-v2.1.0-arm64.apk` + `.sha256` (`08108e58…`). **نُشر
    GitHub release v2.1.0** (latest) مع APK + `.sha256`:
    `https://github.com/Mohammed262626/Fantasy-KL/releases/tag/v2.1.0`
    (البصمة المنشورة طابقت المحلية). migrations 0026–0029 مطبّقة على 54322.

- **صفحة فريق المنافس: XI الفعلي بعد التبديلات التلقائية (2026-12-16)**: كان الملعب
  يُبنى من `uni_squad_picks` المجمّدة، فبعد انتهاء الجولة يبقى يعرض تشكيلة ما قبل
  التبديل (والكابتن القديم) فيجمع أقل من الرقم في الترويسة (مثال: «اولاد الحلة» GW2
  الترويسة 19 والملعب 9). الحل: عند `uni_squad_gameweek(...).subs_applied = true`
  نعرض `UniGwResult.squad` (بأسهم الدخول/الخروج والكابتن الفعلي)؛ قبل ذلك تبقى
  `uniRivalSquadProvider` المجمّدة. تحقّق: `sum(points*(is_captain?2:1))` = 19 و11
  أساسياً و`base_points`=19. اختباران جديدان في `app/test/uni_rival_test.dart`؛
  `flutter analyze` نظيف و`flutter test` **198/198**. (`4d33177`)
- **إيميل إعادة التعيين بالعربية (2026-12-16)**: كان GoTrue يرسل القالب الإنجليزي
  الافتراضي. أُضيف `supabase/templates/recovery.html` (عربي RTL، هوية KaMSA) ويُستضاف
  على جذر Caddy في `/srv/www/kamsa-email/recovery.html`، وGoTrue يجلبه عبر HTTP
  (`GOTRUE_MAILER_TEMPLATES_RECOVERY`) مع موضوع عربي. `tool/apply_auth_smtp.sh` صار
  ينشر القالب ويضبط المتغيّرات عند إعادة إنشاء حاوية auth (بلا `supabase start`)؛
  و`supabase/config.toml` يعكس الإعداد للتطوير المحلي. تحقّق: إعادة تشغيل الحاوية
  وتحميل قالب `recovery` بلا أخطاء، وإرسال `/recover` أعاد 200 بلا خطأ mailer.
  (`ff8cd18`)
- **قائمة اختيار الجولة في تبويب النقاط (2026-12-16)**: عنوان GW صار `PopupMenuButton`
  يسرد كل الجولات (مع علامة على الحالية) للوصول المباشر إلى GW1 بدل الأسهم المتكرّرة.
  `flutter analyze` نظيف و`flutter test` 198/198. (`b5b60ce`)
- **النشر (2026-12-16)**: `web.yml` run `49807687109` نجح → GitHub Pages + نسخة الخادم
  (`app/tool/fetch_web.sh 49807687109`)؛ `android.yml` run `49808614851` نجح → إصدار
  **v2.6.6** (`uni-v2.6.6-arm64.apk` 23,914,100 بايت + `.sha256`). النسختان تحويان إصلاح
  صفحة المنافس وقائمة الجولات. CI: تحليل Flutter + الاختبارات نجحا؛ pgTAP حمراء بيئية
  (خارج النطاق كما هو موثّق).

## القرارات

- **FCM بدون google-services.json**: التهيئة بقيم من `.env` (FCM_PROJECT_ID/APP_ID/
  API_KEY/SENDER_ID) بدل إضافة Gradle plugin — يسمح بالبناء والتشغيل الآن، وpush
  يتوقف بهدوء لو المفاتيح غير موجودة (الإشعارات المحلية تبقى تعمل).
- **تثبيت لغة FFM**: أُبقيت سقالة الشاشات ورقية (ورق كسلا) وألواح المحتوى داكنة،
  حتى لا تنقلب هوية التطبيق الورقية؛ الألوان في `design/ffm_theme.dart` وحدها.
- **قوائم Popup بقيت ورقية**: عناصرها نص داكن افتراضي، فتحويل خلفيتها للداكن كان
  سيجعلها غير مقروءة؛ تُراجع لاحقاً إن احتجنا قائمة داكنة كاملة.
- **الاختيار / بيانات التبادل لم تُلمس**: التعميم بصري فقط؛ منطق `_pending` وRPC
  والتحقق بقي كما هو.
- **استخدام getToken() المهجور في firebase_messaging 17**: لأن `register()/onRegistered`
  الجديدة تُرجع Firebase Installation ID وليس FCM registration token المطلوب في FCM v1.
- **الإشعارات المحلية تبقى شبكة أمان**: لا تُعطَّل إلا عند وجود توكن مسجّل فعلياً.
- **`0012` طُبّقت على الإنتاج المحلي** (54322) و`push-send` يعمل بدون إعادة تشغيل
  الخدمة. المتبقي فقط الأسرار ومفاتيح FCM.

- **مقعد البدلاء مرتّب بالمراكز لا مقيّد بها**: بعد تبديل عابر للمراكز قد يحوي
  البدلاء دفاعين بلا وسط؛ ترتيب GK→DEF→MID→FWD يُطبَّق كأولوية عرض، والمحرك
  (`uni_autosub_legal`) يقبل أي تركيبة. الاشتراط القديم (بديل واحد لكل مركز) كان
  سيمنع التبديل العابر المطلوب.
- **عمود `slot` مستقل** بدل إعادة استخدام `sub_order`: `sub_order` يبقى لترتيب
  التبديل التلقائي، و`slot` للملعب (1..11 أساسيون، 12..15 بدلاء) بقيد فريد
  deferrable لأن `uni_set_lineup` يعيد كتابة كل الـslots في UPDATE واحد.
- **الانتقال يُنفَّذ بـUPDATE في المكان لا INSERT+DELETE**: `uni_squad_sub_order` فريد
  **غير مؤجَّل**، فإعادة استخدام `sub_order` قبل حذف صف الخارج تكرّر المفتاح. تحديث
  `player_id`/`purchase_price` على نفس الصف يحفظ `slot`/`sub_order`/الشارة بلا تكرار عابر،
  ويُبقي القيد الفريد قوياً كما هو (لم يُخفَّف ولم يُجعَل deferrable).
- **لا تُعرَض رسالة قاعدة البيانات للمستخدم**: الفرع الافتراضي في `_friendly` يعرض رسالة
  عربية عامة؛ رسائل الأخطاء المعروفة (deadline/over_budget/…) تُخطَّط كما هي.

## المهمة التالية

- **تحقق المستخدم من v2.8.0 (2026-12-20)**: تثبيت `uni-v2.8.0-arm64.apk` على الجهاز والتأكد من شاشة «ما الجديد»
  (توقع الفائز) وظهور بطاقة «توقع الفائز» أعلى تبويب الوقائع في تفاصيل المباراة مع نسب الجمهور. كما يجب
  نشر لوحة الأدمن عبر `web.yml` بعد commit البحث والتحقق من البحث بالبريد/اسم الفريق.

- **تحقق المستخدم من v2.7.0 (2026-12-20)**: تثبيت `uni-v2.7.0-arm64.apk` على الجهاز والتأكد من ظهور شاشة «ما الجديد» مرة واحدة،
  ومن ظهور مباريات نصف النهائي (B33×B31 وB30×B34) ضمن GW4 (الموعد النهائي 2026-12-21 12:30 UTC)، وأنه لا يمكن اختيار أكثر من 4 من أي نادٍ الآن.
  ملاحظة: حد 6 للفريقين المتأهلين يُطبَّق تلقائياً عند إنشاء GW5 بمباراتين بين ناديين مختلفين (النهائي). أسئلة مفتوحة أقدم (APK 2.6.9/الجهاز،
  حذف المستخدم التجريبي، `dev-site`، `fail2ban`، التنظيف، pgTAP، إضافة B31×B35 المؤجلة إن لزم) ما زالت قائمة.

- **التحقق من الترحيل السحابي `KPL` (2026-12-19)**: (1) انتظار نتائج CI لبناء الويب
  (`web.yml`) وبناء APK تجريبي (`android.yml -f publish=false`) والتحقق من البريد/الدخول
  من الويب السحابي. (2) عند تأكيد المستخدم: بناء/نشر APK جديد بإصدار أحدث وإيقاف حاويات
  `supabase_*_Fantasy-KL` + `kamsa-functions.service` (مع **إبقاء الـvolumes** للتراجع)،
  ثم إغلاق منفذ 54321 عن الإنترنت. (3) ملاحظة Free: تعديل قالب البريد ممنوع والإيميل
  يصل بالإنجليزية الافتراضية؛ المشروع يُpause بعد 7 أيام خمول. (4) أسئلة مفتوحة سابقة:
  `dev-site` على 4321، تثبيت `fail2ban`، تنظيف `.cache/{ms-playwright,huggingface}` (~1.3GB).
  (5) اختبارات pgTAP في CI تفشل أصلاً (17 فشلاً في 5 ملفات) — دَين تقني مستقل عن الترحيل.

- **إكمال الانتقال للسيرفر الجديد (2026-12-18)**: المتبقّي: (0) **بدء العمل من السيرفر
  الجديد**: `ssh root@51.91.124.82` ثم `opencode` (السجل كله موجود — 31 جلسة؛ استأنف هذه
  الجلسة). (1) نشر الويب أُنجز بالفعل (`fetch_web.sh` سُحب قبلاً). (2) تحقّق
  حيّ من وصول إيميل إعادة التعيين (SMTP Gmail من السيرفر الجديد) ثم حذف المستخدم التجريبي
  `5616b529-…`. (3) بعد تأكيد عمل APK **v2.6.8** على الجهاز، يمكن إغلاق منفذ **54321** عن
  الإنترنت (يصير الوصول عبر `supabase.51.91.124.82.nip.io` فقط) وإيقاف السيرفر القديم
  `162.35.15.216` نهائياً (يبقى كنسخة باردة حالياً).

- **نشر إصلاحَي اليوم (2026-12-16)**: (1) إصلاح صفحة فريق المنافس + قائمة الجولات →
  `flutter analyze` نظيف و198/198 محلياً، يحتاج دفع + نشر ويب (`web.yml`) وإصدار APK
  (`android.yml`). (2) قالب الإيميل العربي مطبّق حيّاً على الخادم؛ تحقّق من وصول رسالة
  إعادة التعيين بشكلها العربي، وبعد تأكيد المستخدم نجاح تدفّق إعادة التعيين → احذف
  المستخدم التجريبي `muhasalahms+kamsatest@gmail.com` (`5616b529-…`). (3) عنصر مفتوح:
  إضافة مباراة GW2 الناقصة (B31×B35) بحالة `postponed` إن أرادها المستخدم.

- **لوحة الإدارة — المرحلة 3 (محرر أحداث المباراة) (2026-12-14)**: ~~المتبقي~~ **أُنجزت
  ونُشرت** (`a5bc095`) — `match_editor_page.dart` في تصميم `K` يغطّي الإعداد/المراحل/
  الأحداث/التراجع/النشر/إعادة الفتح عبر RPCs `uni_match_admin_*`، مع نقطة دخول من
  `admin_fixtures`. المراحل الثلاث اكتملت. المتبقّي المفيد لاحقاً: مراجعة بصرية يدوية
  للحالات الحدّية (مباراة بلا تشكيل، خطأ شبكة أثناء حدث).

- **البدل التلقائي — المتبقّي (2026-12-14)**: (1) ~~نشر نسختَي الويب عبر CI~~ تم؛ الويب
  صار على GitHub Pages (`/app/` و`/admin/`) عبر `gh workflow run web.yml`، ونسخة الخادم
  تبقى كبديل وتُنزَّل بـ`cd app && ./tool/fetch_web.sh`. (2) تحديث
  الاختبارات القديمة الحمراء إن أراد المستخدم (بيئية، خارج النطاق — تسقط أيضاً في CI).

- **6 ورشات لتطبيق الجامعة — المرحلة التالية = 6 (نسيان كلمة المرور)**:
  المتبقّي: (6) نسيان كلمة المرور (إخبار
  المستخدم بمراسلة واتساب الأدمن `00249967827496`؛ الأدمن يولّد كلمة مرور مؤقتة تُستعمل
  مرة واحدة؛ إلزام التغيير عند الدخول؛ حسابات الأدمن لا تُعاد بهذه الطريقة؛ أدمن فقط من
  الخادم؛ مع تسجيل العملية). **لا مفاتيح سرّية أو توكن بوت في التطبيق.** والاختبارات
  المطلوبة: التحقق، الصلاحيات، إعادة تعيين كلمة المرور. **بلا بناء APK/ويب بعد الانتهاء.**

- **نتائج المباريات — بقي لوحة الإدارة والتحقق الحقيقي (2026-12-14)**: الخادم مطبّق حيّاً
  (`0049`–`0055`، بيانات حيّة سليمة)، وتطبيق الجامعة **v2.6.1 نُشر** (APK سليم
  `2061`/`2.6.1`؛ بديل 2.6.0 المعطوب). **نسخة الويب مؤجّلة بطلب المستخدم** (بناء `dart2js`
  يضغط الذاكرة) — تحتاج إعادة بناء ونشراً لاحقاً. بقي: (1) بناء لوحة الإدارة ونشرها بعد
  موافقة، (2) عند أول مباراة حقيقية (مباريات GW2 تبدأ 14–17 ديسمبر): إدخال التشكيلات في
  المحرر ثم الأحداث تدريجياً والتحقق من الشاشات على بيانات حقيقية، (3) إضافة اختبارات pgTAP
  للجداول والدوال الجديدة.

- **إضافة قسم «Status» داخل صفحة More (مؤجّل البناء — بانتظار الموافقة)**: لا صفحة جديدة؛
  تبويبان بنمط My Team/Points/Transfers («الحالة» افتراضياً + «المزيد» = محتوى الصفحة الحالي
  بلا تغيير)، وشريط التنقل السفلي كما هو. بطاقات تبويب Status بالترتيب: (1) النقاط/الترتيب
  (نقاط الجولة، المجموع، ترتيب الجولة، الترتيب العام، عدد المدراء، رقم الفريق)، (2) الانتقالات/
  المالية (انتقالات الجولة، الإجمالي، قيمة التشكيلة، الرصيد — **بدون شرائح chips** لأن الدوري
  الجامعي لا يملكها)، (3) حالة الجولة (أيام المباريات وحالتها)، (4) ملخّص الجولة (الأعلى،
  المتوسط، الأكثر اختياراً، الأكثر قيادة، نائب القائد، انتقالات، chips، زر Team of the Week)،
  (5) أكثر 5 انتقالات دخولاً، (6) أكثر 5 خروجاً، (7) أفضل اللاعبين بالجولة (تمرير أفقي + مكان
  فارغ للجولة القادمة)، (8) أغلى 5 فرق، (9) أفضل 5 دوريات (متوسط النقاط)، (10) أخبار الإصابات
  (زر Load More)، (11) لاعبون مضافون حديثاً.
  - **قرارات مثبّتة (2026-12-13)**: أخبار الإصابات — تُضاف حقول حالة/خبر إلى `uni_players`
    وتُدار من تبويب اللاعبين في لوحة الإدارة (تقود أيضاً أيقونة القميص أصفر=مشكوك، أحمر=غير
    متاح، نجمة=Team of the Week)؛ الشرائح تُخفى كلياً؛ قيمة التشكيلة = مجموع أسعار السوق
    الحالية (`uni_players.price`).
  - **ناقص في الخادم (يُبنى وقت التنفيذ)**: RPC لترتيب/حالة المدير في جولة محددة، أكثر
    انتقالات دخولاً/خروجاً، ملخّص «الأكثر اختياراً/قيادة»، قيمة الفرق وأفضل الدوريات،
    Team of the Week، أفضل اللاعبين بالجولة، وحقول حالة/أخبار اللاعب.
  - **موجود ويعاد استخدامه**: `uni_general_standings`/`uni_gw_summary`/`uni_player_ownership`/
    `uni_squad_lineup`، جداول `uni_*`، `JerseyPainter`/`Uni.kit()`/`_posColor`، نمط التبويبات في
    `home_screen.dart`، `UniPage`/`Uni.card()`/`showUniSheet`، وخريطة `_ar` في `app_strings.dart`.
  - **المرجع البصري**: الصور في جذر المشروع
    (`Screenshot_2026-12-13-23-14-{37,41,43,45,48,50}-*_com.homemade.ffm2.jpg`).
    التخطيط: ترويسة (العنوان + «Gameweek N» + زر تحديث)، تبويبان (الحالة/المزيد)، بطاقات
    داكنة بعنوان ملوّن وصفوف label/value بفواصل، وبطاقات جدولية بصف رأس خفيف وسهم `→` أعلى
    اليمين لفتح القائمة الكاملة. صف اللاعب: قميص + شارة مركز ملوّنة أسفل اليسار + أيقونة حالة
    على القميص (مثلث أصفر=مشكوك، أحمر=غير متاح، نجمة=Team of the Week)، ثم الاسم و«| CLUB».
    «Top Players by Gameweek»: تمرير أفقي بقمصان كبيرة ولوحات أسماء «GW13 15pts».
    «Load More»: شريط بعرض كامل بنص ملوّن في الوسط. الشرائح مُخفاة (قرار). أسلوب التبويبات
    = النمط الممتلئ لدينا (My Team/Points/Transfers) لا الشرطة السفلية في المرجع.
  - **ملاحظة**: لا بناء بدون موافقة صريحة.

- **مراجعة نسخة الويب على الآيفون**: افتح `https://kamsa.162.35.15.216.nip.io/` من Safari،
  تحقق من: (1) تسجيل الدخول وحفظ الجلسة، (2) «إضافة إلى الشاشة الرئيسية» والتشغيل بوضع
  standalone، (3) بناء/تعديل التشكيلة والانتقالات، (4) عدم ظهور شاشة «التحديث» الغريبة على
  الويب (زر تنزيل APK لا معنى له هناك — قد تُخفى لاحقاً)، (5) العمل مع كيبورد جهاز آيفون
  وقائمة الاختيارات.

- **مراجعة v2.5.0 على الجهاز**: (1) الشعار الحقيقي في splash/الدخول، (2) «تشكيلة تلقائية»
  تعطي تشكيلة مختلفة كل ضغطة، (3) قائد+نائب تلقائيان بعد أول تشكيلة، (4) العربية افتراضية
  وRTL مع بقاء الإنجليزية LTR، (5) تغيير اسم الفريق، (6) تأكيد انتقال لاعب احتياطي
  وقائد بلا خطأ وبرسالة عربية عند أي فشل، (7) التطبيق غامق دائماً ولا يظهر منتقي المظهر،
  (8) بنر التحديث ينزّل `uni-v2.5.0-arm64.apk` ويتحقق من البصمة.
  يمكن حذف `v2.3.2`/`v2.4.0` لاحقاً عند الطلب. لا بناء بدون موافقة صريحة.
- **مراجعة v2.3.0 على الجهاز**: (1) تبديل حسابين والتأكد أن البيانات تُبدَّل بالكامل،
  (2) push حقيقي: منشور جديد + نتيجة جولة + تذكير موعد نهائي (مؤقّت systemd مفعّل)،
  (3) لوحة الإدارة على 320/390/768/1024 × فاتح/داكن × RTL بلا تمرير أفقي.
- **ملاحظات تسليم v2.3.0**: لا حقل مخصص للإصابة/الإيقاف (استُخدم `UniPlayer.isActive`)؛
  لا Web Push/PWA في Flutter؛ «الشريط العائم السياقي» نُفّذ كورقة إجراءات.
- **تثبيت v2.2.0** ومراجعة سريعة: (1) الدخول وخيار «Keep me signed in» ثم إعادة تشغيل التطبيق،
  (2) إنشاء فريق من القائمة الرسمية الجديدة (كل الفرق القديمة حُذفت بسبب استبدال اللاعبين)،
  (3) سحب/إفلات لاعب من البدلاء إلى الأساسي، (4) بنر التحديث وصفحة `/update` وتنزيل APK،
  (5) فتح Home على جهاز 320×568 بدون قصّ، (6) محاولة تأكيد انتقال بعد انتهاء الموعد.
- **ملاحظة**: `release.yml` يبني `lib/main.dart` (التطبيق القديم) وليس `uni_main.dart`؛
  إصدارات الجامعة تُبنى محلياً. إن أردنا CI للجامعة، يُضاف target في الـworkflow.

## ملاحظات

- **إدخال مباريات GW3 وحسابها (2026-12-20)**: أُدخلت المباريات الثلاث عبر RPCs الإدارية
  بجلسة `admin@admin.com` (PostgREST + JWT، لأن `app.is_admin()` يعتمد `auth.uid()`)،
  ونُشرت (`played`) ثم `uni_calculate_gameweek(GW3)` → **104 تشكيلة**. النتائج:
  **B33 1-0 B12**، **B35 3-4 B30**، **B35 2-4 B31**. **بدائل الأسماء غير المسجّلة**
  (بموافقة المستخدم «fill gaps from squad»): حسن محمد→حسن أحمد (B30)؛
  عبدالقادر(حارس)→ابوبكر موسى GK و«أحمد حامد» (مسجّل B34)→عبدالقادر عمار (B35 م1)؛
  محمد نورالدين(GK)→محمد معتصم، الصافي→شيخ عبدالله، مصطفى خالد→مصطفى حلبي،
  محمد بدرالدين→محمد صلاح (B31)؛ المولى→صلاح الدين محمد (B35 م2)؛
  محمد عبدالإله→محمد عبده (B12). **GW3 أصبح finished ولا يوجد GW4** → لا جولة حالية؛
  يلزم إنشاء جولة جديدة لمواصلة اللعب. السكربت: `/tmp/opencode/enter_matches.py`.

- **تعليمات السيرفر (2026-12-20)**: أُنشئ `SERVER.md` في المستودع ونُسخ إلى
  `/root/SERVER.md` على `51.91.124.82` (حقائق، حاويات، Caddy، systemd، hosted مقابل
  self-hosted، بناء/نشر، أمان، استكشاف أخطاء). **ملاحظة**: عند الفحص وُجدت حاويات
  `supabase_*_Fantasy-KL` و`kamsa-functions.service` **تعمل مجدداً** (أُعيد تشغيلها
  00:04 UTC) مع بقاء `kamsa-deadline.timer` معطّلاً؛ والمنفذان 54321/54322 منشوران على
  `0.0.0.0` بلا جدار ناري (ufw غير موجود وiptables INPUT=ACCEPT) — يحتاج تقييماً/تقوية.
  **ثم أُوقفت مجدداً** (كل حاويات `supabase_*_Fantasy-KL` + `kamsa-functions.service`
  disabled/inactive، مع إبقاء الـvolumes؛ أُغلقت 54321/54322). **نعمل على Supabase
  العالمي/المستضاف (KPL)**؛ الحاويات المحلية للتراجع فقط.

- **رمز إصدار أندرويد للجامعة = إزاحة ABI + رقم البناء (2026-12-14)**: مع `--split-per-abi`
  يضيف Flutter `abiVersionCode * 1000` إلى `versionCode` (arm64-v8a = 2 → **+2000**)، فالسلسلة
  المقروءة `2.5.2 → 2052` تعني تمرير رقم البناء `52`. `app/tool/build_apk.sh [fast|full] X.Y.Z`
  يعكس ذلك تلقائياً (2.6.0 → 60 → **2060**). يجب أن يبقى الرمز تصاعدياً عبر الإصدارات وإلا
  رفض أندرويد التحديث كتخفيض (نفس عطل «حزمة غير صالحة»).

- **تواريخ شاشات المباريات بالإنجليزية فقط (2026-12-13)**: مساعدات `matchDateLabel` /
  `matchDayFull` تبني أسماء الأيام والأشهر بالإنجليزية (نمط سابق موجود في feed/transfers
  والإدارة أيضاً)؛ لم تُعرَّب في هذه المهمة للبقاء داخل النطاق. تحتاج مستقبلاً إلى أسماء
  أيام/أشهر في `AppStrings` (توجد `dayMonth` مُعرَّبة أصلاً).
- **تراجع المحرر يعرض اسم آخر حدث بالدقيقة** لا آخر من أُنشئ فعلاً (الخادم يحذف الأحدث
  `created_at`)؛ فرق بسيط في نص التأكيد لو أُدخلت الأحداث بترتيب دقائق غير متسلسل.

- **pgTAP حمراء الآن لسبب بيئي (2026-12-12)**: بعد مرور موعد GW1 (13:45 UTC) وبقاء GW1
  `is_current` مع موعد منقضٍ، صارت اختبارات مسار التعديل تفشل (`uni_home_rpc_test` مثلاً
  40/53) لأن مخزونات الاختبار تُدرج جيموويك «حالي» خاصاً بها دون تصفير `is_current` الحقيقي،
  فيرفع `uni_assert_editable` استثناء `deadline_passed`. الإصلاح المقترح (مؤجَّل): تصفير
  `is_current` لكل الجيموويكات الحيّة في بداية كل fixture، أو جعل الاختبارات معزولة عن حالة
  البيانات الحيّة. لم يُنفَّذ لأنه خارج نطاق طلب البيانات.
- **pgTAP: 3 اختبارات قديمة حمراء في `uni_scoring_test.sql`** (10/11/15: «فتح الجولة
  التالية» و«منح الانتقال المجاني») — توقعاتها من زمن `0024/0029` قبل أن تنقل `0044/0045`
  فتح الجولة ومنح الانتقال إلى `uni_advance_gameweeks` عند الموعد. الملف لم يُحدَّث منذ
  `f73b850` (قبل `0044/0045`)، فالفشل سابق لإصلاح `0047` وليس منه. يحتاج تحديث التوقعات
  أو وسماً كهذه الدلالة الجديدة (خارج نطاق هذه المهمة).
- **قاعدة «GW1 مجاناً» بيانات فقط**: لم تُضَف قاعدة على الخادم؛ GW1 مقفلة (الموعد مرّ)
  وGW2 ستفرض الغرامات تلقائياً. إن أردنا ضماناً دائماً (تجديد GW1/موسم جديد) يلزم migration
  يستثني GW1 من الغرامات.
- **نسخة الويب تُجمَّع بـdart2js**: أثناء `flutter build web` يظهر تحذير
  `Unexpected wasm dry run failure (247)` ثم يكمل البناء — لا يؤثر، الحزمة المُسلَّمة JS.
  وإن أردنا AOT/أسرع لاحقاً: `--wasm` (يدعمه Safari الحديث).
- **حزمة الويب تتضمن ملف `.env`** (أصل في `pubspec`): مفتاح النشر publishable فقط (عام
  أصلاً)، لكنه يحمل أيضاً مفاتيح FCM؛ غير سرّية وغير مستخدمة على الويب (PushService يعود
  فوراً عند `kIsWeb`). إن أردنا تجنّبه مستقبلاً: استثنِ `.env` من أصل الويب أو افصله.
- **ملفات مهملة غير متتبعة في الجذر**: `backups/*.sql`، `players_by_batch (1).xlsx`،
  `uni-v2.5.1-arm64.apk.sha256` — تُنظَّف عند الطلب.
- **جلسة `flutter run` عبر الشبكة (متوقفة)**: الجدول الحالي جهاز Redmi Pad Pro
  (Wi-Fi `192.168.100.168`; HyperOS يربط `adbd` بواجهة Wi-Fi فقط، لذا Tailscale مرفوض).
  المفروض: `adb pair` محلياً في Termux ثم نفق SSH عكسي على المنفذ العام 22. الحالة:
  نفق adb-server على `15037` يعمل ويعرض الجهاز، لكن `adb forward` يهبط على الجهاز لا
  السيرفر (لا hot reload). الطريق الصحيح: نفق `-R 15555:192.168.100.168:<connect_port>`
  ليملك adb السيرفر الجهاز، ويحتاج مفتاح adb مطابق؛ حصلنا على pairing port 38543/code
  919620 ومفتاح VPS جديد (16:00) وينتظر نفق `-R 15557:192.168.100.168:38543` ثم
  `adb pair 127.0.0.1:15557 919620`. المنافذ/الأكواد عابرة وتتغير عند إعادة تشغيل
  اللاسلكي. سكربتات: `/root/pad-tunnel.sh`، `/root/connect-pad.sh`.
- لوحة الإدارة منشورة على `https://kamsa-admin.162.35.15.216.nip.io`
  (حساب `admin@kamsa.test`)، وmigration `0011_admin_ops.sql` مطبّقة.
- تطبيق الأندرويد الحالي: **v1.9.0** (versionCode 24).
- edge functions تُدار عبر systemd: `kamsa-functions.service`.
- السيرفر محدود الموارد (1 vCPU / 3.3GB) — ابنِ نسخة واحدة في كل مرة، وأوقف
  الحاويات غير الضرورية قبل البناء الثقيل.
- اختبارات المشروع الحالية: **162 Flutter، 327 pgTAP**، 13 Deno.
- **فجوة مواصفات**: قائمة الجداول لا تتضمن جدول منشورات، وشاشة Feed (خطوة 5)
  تحتاج `uni_posts`؛ يُضاف عند بناء Feed إن لم تُحدَّث القائمة قبلها.
- لقطات FFM المرجعية محفوظة في جذر المشروع
  (`Screenshot_2026-12-05-19-1*.jpg`) — لم تُنقل إلى `design/` بعد، وما زالت
  غير متتبعة في git مع نسخة `backups/app_before_clean_*.sql`.
- **تنبيه**: تطبيق الجامعة (`uni_main`) يستخدم نفس applicationId للتطبيق القديم،
  فتركيب `uni-step1-0.1.0-arm64.apk` (versionCode 25) سيستبدل v1.9.0 على الجهاز.
  إن أردنا التطبيقين معاً، نضيف flavor/applicationId منفصل في خطوة لاحقة.
- **تنظيف المستخدمين (بعد v2.0.1)**: حُذف كل مستخدمي `auth.users` (10) مع بياناتهم
  المتسلسلة (profiles/entries)، وأُنشئ مستخدم واحد **admin@admin.com** بكلمة
  `admin1234`، مؤكَّد البريد، وبروفايله في `app.profiles` بدور `admin`
  (`username=admin`, `display_name=Admin`, `batch=كادر`)، وتحقّق تسجيل الدخول عبر
  `/auth/v1/token`. النسخة الاحتياطية للصفوف المحذوفة في `/tmp/opencode/users_backup.csv`
  و`profiles_backup.csv`. الدوري/المنشور العام بقي (مالكهما NULL).
