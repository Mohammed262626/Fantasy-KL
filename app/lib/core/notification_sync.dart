import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/home/home_providers.dart';
import '../features/pitch/pitch_providers.dart';
import 'app_update.dart';
import 'models.dart';
import 'notifications.dart';

/// Watches app state and turns it into local notifications:
/// deadline reminders, published results, transfer confirmations and new
/// releases. Renders nothing.
class NotificationSync extends ConsumerWidget {
  const NotificationSync({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<AsyncValue<FGameweek?>>(openGameweekProvider, (_, next) {
      final gw = next.asData?.value;
      if (gw != null) {
        NotificationService.instance.scheduleDeadline(gw);
      }
    });

    ref.listen<AsyncValue<GwResult?>>(latestGwResultProvider, (_, next) {
      final result = next.asData?.value;
      if (result != null) {
        NotificationService.instance
            .notifyResult(result.gameweek, result.totalPoints);
      }
    });

    ref.listen<AsyncValue<AppRelease?>>(pendingUpdateProvider, (_, next) {
      final release = next.asData?.value;
      if (release != null) {
        NotificationService.instance.notifyRelease(release);
      }
    });

    return const SizedBox.shrink();
  }
}