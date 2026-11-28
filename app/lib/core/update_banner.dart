import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_update.dart';
import 'theme.dart';

/// Slim "new version" strip shown above the shell content.
class UpdateBanner extends ConsumerWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final release = ref.watch(pendingUpdateProvider).asData?.value;
    if (release == null) return const SizedBox.shrink();

    return UpdateBannerView(
      release: release,
      onOpen: () {
        if (release.url.isEmpty) return;
        launchUrl(Uri.parse(release.url), mode: LaunchMode.externalApplication);
      },
      onDismiss: () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(UpdateChecker.dismissedVersionKey, release.version);
        ref.invalidate(pendingUpdateProvider);
      },
    );
  }
}

/// Pure presentation, used by tests.
class UpdateBannerView extends StatelessWidget {
  const UpdateBannerView({
    super.key,
    required this.release,
    required this.onOpen,
    required this.onDismiss,
  });

  final AppRelease release;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 8, 14, 0),
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
        decoration: BoxDecoration(
          color: K.panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: K.cyan.withValues(alpha: 0.45)),
        ),
        child: Row(
          children: [
            const Icon(Icons.system_update_alt, size: 18, color: K.cyan),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'إصدار جديد ${release.tag} متاح',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            TextButton(
              onPressed: onOpen,
              style: TextButton.styleFrom(
                foregroundColor: K.primary,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'تحميل',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ),
            IconButton(
              onPressed: onDismiss,
              tooltip: 'تجاهل',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close, size: 16, color: K.textDim),
            ),
          ],
        ),
      ),
    );
  }
}