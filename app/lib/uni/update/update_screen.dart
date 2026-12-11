import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import '../../core/app_update.dart';
import '../../core/update_downloader.dart';
import '../../l10n/app_strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'update_banner.dart';

/// In-app updater: download the release APK, verify it, hand it to Android.
class UniUpdateScreen extends ConsumerWidget {
  const UniUpdateScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final release = ref.watch(uniLatestReleaseProvider).asData?.value;
    final info = ref.watch(appInfoProvider).asData?.value;
    final state = ref.watch(updaterProvider);
    final s = AppStrings.of(context);

    return UniPage(
      title: s.t('App update'),
      subtitle: info == null
          ? s.t('Checking…')
          : '${s.t('Installed')} ${appVersionLabel(info)}',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 24),
        children: [
          if (release == null)
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.t('You are up to date'), style: Uni.title(15)),
                  const SizedBox(height: 4),
                  Text(
                    s.t('There is no newer release on GitHub right now.'),
                    style: Uni.body(11.5, color: Uni.dim),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () {
                      ref.invalidate(uniPendingUpdateProvider);
                      ref.invalidate(uniLatestReleaseProvider);
                    },
                    child: Text(s.t('Check again')),
                  ),
                ],
              ),
            )
          else ...[
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.system_update_alt_rounded,
                          size: 20, color: Uni.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text('${s.t('Version')} ${release.version}',
                            style: Uni.title(17)),
                      ),
                      if (release.publishedAt != null)
                        Text(_date(release.publishedAt!),
                            style: Uni.body(9.5, color: Uni.faint)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.t('Download the new APK directly. Android will ask you to '
                        'allow installs from this app the first time.'),
                    style: Uni.body(11, color: Uni.dim),
                  ),
                  const SizedBox(height: 12),
                  _progress(context, ref, release, state),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.t('What is new'), style: Uni.title(13)),
                  const SizedBox(height: 7),
                  Text(
                    release.notes.trim().isEmpty
                        ? s.t('No release notes were provided.')
                        : release.notes,
                    maxLines: 18,
                    overflow: TextOverflow.ellipsis,
                    style: Uni.body(11, color: Uni.dim, weight: FontWeight.w400),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Center(
            child: TextButton.icon(
              onPressed: () => launchUrl(
                Uri.parse(release?.url.isNotEmpty == true
                    ? release!.url
                    : 'https://github.com/Mohammed262626/Fantasy-KL/releases'),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.open_in_new, size: 15),
              label: Text(s.t('Open the releases page'),
                  style: Uni.body(10.5, color: Uni.dim)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) => Container(
        padding: const EdgeInsets.all(14),
        decoration: Uni.card(),
        child: child,
      );

  Widget _progress(
    BuildContext context,
    WidgetRef ref,
    AppRelease release,
    UpdateState state,
  ) {
    final apk = release.apkAsset;
    final s = AppStrings.of(context);
    if (apk == null) {
      return Text(
        s.t('This release has no APK attached — open the releases page instead.'),
        style: Uni.body(11, color: Uni.amber),
      );
    }

    switch (state.phase) {
      case UpdatePhase.idle:
      case UpdatePhase.error:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (state.error != null) ...[
              Text(state.error!, style: Uni.body(11, color: Uni.warn)),
              const SizedBox(height: 8),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () =>
                    ref.read(updaterProvider.notifier).start(release, apk),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: Text('${s.t('Download')} ${_mb(apk.size)}',
                    style: Uni.title(12.5, color: Uni.onAccent)),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        );
      case UpdatePhase.downloading:
      case UpdatePhase.verifying:
        final pct = (state.progress * 100).clamp(0, 100).toStringAsFixed(0);
        final verifying = state.phase == UpdatePhase.verifying;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(verifying ? s.t('Verifying file…') : s.t('Downloading…'),
                    style: Uni.title(12)),
                const Spacer(),
                Text('$pct%', style: Uni.num(14, color: Uni.accent)),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                minHeight: 7,
                value: state.progress,
                backgroundColor: Uni.surface3,
                color: Uni.accent,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text('${_mb(state.received)} / ${_mb(state.total)}',
                    style: Uni.body(9.5, color: Uni.faint)),
                const Spacer(),
                Text('${_mb(state.speed.round())}/s',
                    style: Uni.body(9.5, color: Uni.faint)),
              ],
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => ref.read(updaterProvider.notifier).cancel(),
              style: TextButton.styleFrom(foregroundColor: Uni.warn),
              child: Text(s.t('Cancel')),
            ),
          ],
        );
      case UpdatePhase.ready:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.check_circle_rounded,
                    size: 17, color: Uni.green),
                const SizedBox(width: 6),
                Text(s.t('Downloaded and verified'),
                    style: Uni.body(11, color: Uni.green)),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _install(context, state.path),
                icon: const Icon(Icons.install_mobile_rounded, size: 18),
                label: Text(s.t('Install update'),
                    style: Uni.title(12.5, color: Uni.onAccent)),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        );
    }
  }

  Future<void> _install(BuildContext context, String? path) async {
    if (path == null) return;
    final s = AppStrings.of(context);
    try {
      final res = await OpenFilex.open(path);
      if (res.type == ResultType.permissionDenied) {
        if (context.mounted) {
          showUniToast(
              context,
              s.t('Allow "Install unknown apps" for this app, then try again.'),
              error: true);
        }
        try {
          await const AndroidIntent(
            action: 'android.settings.MANAGE_UNKNOWN_APP_SOURCES',
            data: 'package:com.kamsa.fantasy_kl',
          ).launch();
        } catch (_) {}
      } else if (res.type != ResultType.done) {
        if (context.mounted) {
          showUniToast(
              context,
              s.t('Could not open the installer. Try the releases page.'),
              error: true);
        }
      }
    } catch (_) {
      if (context.mounted) {
        showUniToast(
            context,
            s.t('Could not open the installer. Try the releases page.'),
            error: true);
      }
    }
  }

  static String _date(DateTime d) =>
      '${d.day}/${d.month}/${d.year}';

  static String _mb(int bytes) {
    if (bytes <= 0) return '—';
    final mb = bytes / (1024 * 1024);
    return mb >= 1
        ? '${mb.toStringAsFixed(1)} MB'
        : '${(bytes / 1024).round()} KB';
  }
}