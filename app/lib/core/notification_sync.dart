import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/home/home_providers.dart';
import '../features/pitch/pitch_providers.dart';
import 'app_update.dart';
import 'models.dart';
import 'notifications.dart';
import 'push.dart';

/// Watches app state and turns it into local notifications:
/// deadline reminders, published results, transfer confirmations and new
/// releases. Renders nothing.
///
/// When a push token is registered on the server, the server already delivers
/// results and deadline reminders, so the matching local notifications are
/// skipped to avoid doubles.
class NotificationSync extends ConsumerStatefulWidget {
  const NotificationSync({super.key});

  @override
  ConsumerState<NotificationSync> createState() => _NotificationSyncState();
}

class _NotificationSyncState extends ConsumerState<NotificationSync> {
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    // Register the device token as soon as there is a session.
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      if (state.session != null) PushService.instance.ensureRegistered();
    });
    PushService.instance.ensureRegistered();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<FGameweek?>>(openGameweekProvider, (_, next) {
      final gw = next.asData?.value;
      if (gw != null && !PushService.instance.active) {
        NotificationService.instance.scheduleDeadline(gw);
      }
    });

    ref.listen<AsyncValue<GwResult?>>(latestGwResultProvider, (_, next) {
      final result = next.asData?.value;
      if (result != null && !PushService.instance.active) {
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