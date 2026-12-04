import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import '../../core/app_update.dart';
import '../../core/kamsa_top_bar.dart';
import '../../core/paper_theme.dart';
import '../../core/update_downloader.dart';

/// تحديث التطبيق — download the release APK in-app and hand it to the
/// system installer (which enforces the same signing key, so a tampered file
/// can never replace the app).
class UpdateScreen extends ConsumerWidget {
  const UpdateScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final releaseAsync = ref.watch(appReleaseProvider);
    final release = releaseAsync.value;
    final state = ref.watch(updaterProvider);
    final info = ref.watch(appInfoProvider).value;

    return Scaffold(
      backgroundColor: P.paper,
      body: PaperBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              KamsaTopBar(
                subtitle: 'تحديث التطبيق',
                displayName: '',
                trailing: Pressable(
                  onTap: () => context.pop(),
                  radius: 3,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: paperCard(radius: 3, shadow: false),
                    child: Text('رجوع', style: pLabel(10.5, color: P.ink)),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 16, 14, 28),
                  children: [
                    _versionCard(context, release, info == null ? '—' : appVersionLabel(info)),
                    const SizedBox(height: 16),
                    _stateCard(context, ref, release, state),
                    if (release != null && release.notes.trim().isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _notes(release),
                    ],
                    const SizedBox(height: 16),
                    _fallback(context, release),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ version

  Widget _versionCard(BuildContext context, AppRelease? release, String installed) {
    final apk = release?.apkAsset;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: paperCard(radius: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PIcon(PIconType.star, size: 16, color: P.green),
              const SizedBox(width: 7),
              Text('الإصدارات', style: pTitle(14)),
              const Spacer(),
              if (apk != null)
                Text(_mb(apk.size), style: pLabel(10, color: P.muted)),
            ],
          ),
          const SizedBox(height: 10),
          _row('المنصّب على جهازك', installed),
          const SizedBox(height: 6),
          _row('أحدث إصدار', release == null ? 'ما قدرنا نجيب الأخبار' : release.tag,
              strong: true),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool strong = false}) => Row(
        children: [
          Text(label, style: pLabel(10.5, color: P.muted)),
          const Spacer(),
          Text(value, style: pBody(12, color: strong ? P.green : P.ink, weight: FontWeight.w800)),
        ],
      );

  // -------------------------------------------------------------- states

  Widget _stateCard(BuildContext context, WidgetRef ref, AppRelease? release, UpdateState s) {
    final apk = release?.apkAsset;
    Widget body;

    switch (s.phase) {
      case UpdatePhase.idle:
        body = _action(context, ref, release, apk);
      case UpdatePhase.downloading:
        body = _downloading(context, ref, s);
      case UpdatePhase.verifying:
        body = Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: P.green),
            ),
            const SizedBox(width: 10),
            Text('نتحقق من الملف…', style: pBody(12)),
          ],
        );
      case UpdatePhase.ready:
        body = Row(
          children: [
            Expanded(
              child: Pressable(
                onTap: () => _install(context, s.path),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: paperCard(fill: P.green, radius: 4, shadow: false),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('تثبيت الإصدار ${release?.version ?? ''}',
                          style: pTitle(12.5, color: P.paper)),
                      const SizedBox(width: 6),
                      PIcon(PIconType.transfer, size: 15, color: P.paper),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      case UpdatePhase.error:
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.error ?? 'فشل التحميل', style: pBody(11.5, color: P.rust)),
            const SizedBox(height: 10),
            Pressable(
              onTap: () {
                ref.read(updaterProvider.notifier).cancel();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: paperCard(radius: 3, shadow: false),
                child: Text('حاول تاني', style: pLabel(11, color: P.ink)),
              ),
            ),
          ],
        );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: paperCard(radius: 5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [body]),
    );
  }

  Widget _action(BuildContext context, WidgetRef ref, AppRelease? release, ReleaseAsset? apk) {
    if (release == null || apk == null) {
      return Text(
        'ما في ملف تحديث متاح — افتح صفحة الإصدارات على GitHub.',
        style: pBody(11.5, color: P.muted),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('تحديث ${release.version} متاح', style: pTitle(14)),
        const SizedBox(height: 4),
        Text('الملف ${_mb(apk.size)} — بينزل مرة وحدة ويُثبَّت من نفس التطبيق.',
            style: pBody(11, color: P.muted)),
        const SizedBox(height: 12),
        Pressable(
          onTap: () => ref.read(updaterProvider.notifier).start(release, apk),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: paperCard(fill: P.green, radius: 4, shadow: false),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                PIcon(PIconType.transfer, size: 16, color: P.paper),
                const SizedBox(width: 8),
                Text('نزّل التحديث', style: pTitle(12.5, color: P.paper)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _downloading(BuildContext context, WidgetRef ref, UpdateState s) {
    final pct = (s.progress * 100).clamp(0, 100).toStringAsFixed(0);
    final speed = s.speed > 0 ? '${_mb(s.speed.round())}/ث' : '—';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('جاري التحميل', style: pTitle(13)),
            const Spacer(),
            Text('$pct٪', style: pNum(16, color: P.green)),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: s.progress,
            minHeight: 8,
            backgroundColor: P.paperShade,
            color: P.green,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text('${_mb(s.received)} / ${_mb(s.total)}', style: pLabel(10, color: P.muted)),
            const Spacer(),
            Text(speed, style: pLabel(10, color: P.muted)),
          ],
        ),
        const SizedBox(height: 12),
        Pressable(
          onTap: () => ref.read(updaterProvider.notifier).cancel(),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: paperCard(radius: 3, shadow: false),
            child: Text('إلغاء', style: pLabel(11, color: P.rust)),
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------------------- notes

  Widget _notes(AppRelease release) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: paperCard(fill: P.paperShade, radius: 4, shadow: false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('شنو الجديد', style: pTitle(13)),
          const SizedBox(height: 8),
          Text(
            release.notes,
            maxLines: 14,
            overflow: TextOverflow.ellipsis,
            style: pBody(11.5, color: P.inkSoft, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _fallback(BuildContext context, AppRelease? release) {
    final url = release?.url ?? '';
    if (url.isEmpty) return const SizedBox.shrink();
    return Center(
      child: TextButton(
        onPressed: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
        child: Text('افتح صفحة الإصدارات على GitHub',
            style: pLabel(10.5, color: P.muted)),
      ),
    );
  }

  // -------------------------------------------------------------- install

  Future<void> _install(BuildContext context, String? path) async {
    if (path == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final res = await OpenFilex.open(path);
      if (res.type == ResultType.permissionDenied) {
        // «تثبيت التطبيقات من مصادر غير معروفة» is off for this app
        messenger.showSnackBar(const SnackBar(
          content: Text('فعّل «تثبيت التطبيقات من مصادر غير معروفة» لهذا التطبيق ثم أعد المحاولة'),
        ));
        await _openInstallSettings();
      } else if (res.type != ResultType.done) {
        messenger.showSnackBar(const SnackBar(
          content: Text('ما قدرنا نفتح المُثبِّت — افتح صفحة الإصدارات على GitHub'),
        ));
      }
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
        content: Text('ما قدرنا نفتح المُثبِّت — افتح صفحة الإصدارات على GitHub'),
      ));
    }
  }

  Future<void> _openInstallSettings() async {
    try {
      await AndroidIntent(
        action: 'android.settings.MANAGE_UNKNOWN_APP_SOURCES',
        data: 'package:com.kamsa.fantasy_kl',
      ).launch();
    } catch (_) {}
  }

  static String _mb(int bytes) {
    if (bytes <= 0) return '—';
    final mb = bytes / (1024 * 1024);
    return mb >= 1 ? '${mb.toStringAsFixed(1)} MB' : '${(bytes / 1024).round()} KB';
  }
}
