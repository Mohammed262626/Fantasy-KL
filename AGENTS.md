# AGENTS.md — KaMSA Fantasy KL

## المشروع (فحص سريع)

- **Stack:** Flutter 3.44.9 / Dart 3.12 (تطبيق أندرويد + لوحة إدارة ويب منفصلة)،
  Riverpod + go_router، Supabase self-hosted على نفس السيرفر.
- **المسارات:** `app/` تطبيق Flutter، `app/lib/admin_main.dart` لوحة الإدارة (Flutter Web)،
  `app/tool/` سكربتات البناء، `supabase/` migrations + edge functions + pgTAP،
  `design/` نماذج التصميم.
- **التشغيل والفحص:**
  - `cd app && flutter pub get && flutter analyze && flutter test`
  - بناء APK: `./tool/build_apk.sh fast|full` أو
    `flutter build apk --release --split-per-abi --target-platform android-arm64`
  - لوحة الإدارة: `./tool/build_admin.sh` (تُنشر إلى `/srv/www/kamsa-admin`)
  - قاعدة البيانات: `supabase migration up` و `supabase test db` (pgTAP)
  - Deno: `/root/.deno/bin/deno test supabase/functions/publish-gameweek/scoring_test.ts`
  - الإصدارات: `gh release create vX.Y.Z --target main ...`
- **ملاحظات تشغيل:** Supabase العام عبر `https://supabase.162.35.15.216.nip.io`،
  لوحة الإدارة على `https://kamsa-admin.162.35.15.216.nip.io`،
  وخدمة edge functions عبر systemd `kamsa-functions.service`.
  السيرفر 1 vCPU / 3.3GB RAM — لا تشغّل أكثر من بناء ثقيل واحد في الوقت نفسه.

## القواعد

- **الذاكرة:** في بداية كل جلسة اقرأ `PROGRESS.md` أولًا. بعد كل مهمة حدّثه بـ
  (ما تم / القرارات وسببها / المهمة التالية / ملفات مهمة). لا تعتمد على المحادثة للتذكر.

- **الانضباط:** نفّذ المطلوب فقط، لا تعدّل ملفات خارج النطاق، وسجّل أي ملاحظات جانبية
  في `PROGRESS.md` تحت "ملاحظات" بدل تنفيذها. قبل أي تعديل يمس أكثر من 3 ملفات اكتب
  خطة من 3-5 نقاط وانتظر موافقتي. بعد كل تعديل شغّل الاختبار/البناء/الـ lint وأصلح
  الفشل قبل المتابعة. لو فشلت نفس المحاولة مرتين توقف واستدعِ الـ agent `hard` أو اسألني.

- **توفير التوكن:** لا تقرأ ملفات كاملة إلا للضرورة (استخدم grep ومقاطع محددة)، لا تعد
  قراءة ملف قرأته للتو، ردود قصيرة بدون شرح غير مطلوب. لو المحادثة طالت أو تغيّر الموضوع،
  حدّث `PROGRESS.md` واقترح عليّ جلسة جديدة.

- **الانحراف:** لو الطلب غامض اسأل سؤالًا واحدًا. لو ابتعدت عن الهدف اذكره في سطر وارجع له.