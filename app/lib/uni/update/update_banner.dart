// Update check + pinned banner for the university app.
//
// The check runs on every app open (when the Auto-update setting is on) and
// asks the Supabase `latest-release` edge function (GitHub token stays on the
// server), falling back to the public GitHub API. Failures are silent.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_update.dart';
import '../../l10n/app_strings.dart';
import '../settings.dart';
import '../theme.dart';

/// Latest published release that is genuinely newer than the installed app.
/// Null when the network failed or the app is already current.
///
/// Callers decide whether to show it: the shell only does so when the
/// Auto-update setting is on, while "Check for updates" can read it directly.
final uniLatestReleaseProvider = FutureProvider<AppRelease?>((ref) async {
  final release = await UpdateChecker().latest(force: true);
  if (release == null || release.version.isEmpty) return null;

  final info = await PackageInfo.fromPlatform();
  if (!isNewerVersion(release.version, info.version)) return null;
  return release;
});

/// The same release, but only when automatic checks are enabled and the
/// manager has not dismissed that version. The pinned banner watches this.
final uniPendingUpdateProvider = FutureProvider<AppRelease?>((ref) async {
  final settings = await ref.watch(uniSettingsProvider.future);
  if (!settings.autoUpdate) return null;

  final release = await ref.watch(uniLatestReleaseProvider.future);
  if (release == null) return null;
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(UpdateChecker.dismissedVersionKey) == release.version) {
      return null;
    }
  } catch (_) {}
  return release;
});

Future<void> dismissUpdateVersion(String version) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(UpdateChecker.dismissedVersionKey, version);
  } catch (_) {}
}

/// Pinned strip shown above every shell tab while an update is available.
class UniUpdateBanner extends ConsumerWidget {
  const UniUpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final release = ref.watch(uniPendingUpdateProvider).asData?.value;
    if (release == null) return const SizedBox.shrink();
    final s = AppStrings.of(context);

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.fromLTRB(11, 7, 5, 7),
      decoration: BoxDecoration(
        color: Uni.surface2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Uni.accent.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Uni.accent.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.system_update_alt_rounded,
                size: 16, color: Uni.accent),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${s.t('Update')} ${release.tag} ${s.t('available')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Uni.title(11.5, color: Uni.text)),
                Text(s.t('Tap to download and install'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Uni.body(9, color: Uni.faint)),
              ],
            ),
          ),
          TextButton(
            onPressed: () => context.push('/update'),
            style: TextButton.styleFrom(
              foregroundColor: Uni.accent,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 34),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: Uni.title(11.5, color: Uni.accent),
            ),
            child: Text(s.t('Update')),
          ),
          IconButton(
            onPressed: () async {
              await dismissUpdateVersion(release.version);
              ref.invalidate(uniPendingUpdateProvider);
            },
            tooltip: s.t('Later'),
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close_rounded, size: 15, color: Uni.faint),
          ),
        ],
      ),
    );
  }
}