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
/// It lives in the shell, so it runs on every tab — the deadline reminders used
/// to depend on the pitch screen being opened, which is why they never fired
/// for managers who stayed on the home tab.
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
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    // Register the device token as soon as there is a session.
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      if (state.session != null) {
        PushService.instance.ensureRegistered();
        _askPermissionOnce();
      }
    });
    PushService.instance.ensureRegistered();
    _askPermissionOnce();
    _primeCurrentState();
  }

  /// Acts on the values that already exist when the app starts — `ref.listen`
  /// in Riverpod 3 only reports *later* changes, so without this nothing was
  /// ever scheduled or shown for the current gameweek/result/release.
  Future<void> _primeCurrentState() async {
    await _askPermissionOnce();
    if (!mounted) return;

    if (!PushService.instance.active) {
      try {
        final gw = await ref.read(openGameweekProvider.future);
        if (gw != null && mounted) {
          await NotificationService.instance.scheduleDeadline(gw);
        }
      } catch (e) {
        debugPrint('[notif] deadline prime failed: $e');
      }
      if (!mounted) return;

      try {
        final result = await ref.read(latestGwResultProvider.future);
        if (result != null && mounted) {
          await NotificationService.instance
              .notifyResult(result.gameweek, result.totalPoints);
        }
      } catch (e) {
        debugPrint('[notif] result prime failed: $e');
      }
      if (!mounted) return;
    }

    try {
      final release = await ref.read(pendingUpdateProvider.future);
      if (release != null && mounted) {
        await NotificationService.instance.notifyRelease(release);
      }
    } catch (e) {
      debugPrint('[notif] release prime failed: $e');
    }
  }

  /// Android 13+ silently drops every notification without this permission,
  /// so ask for it once after login instead of waiting for the settings screen.
  Future<void> _askPermissionOnce() async {
    if (_asked) return;
    _asked = true;
    await NotificationService.instance.ensurePermission();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Deadline reminders: scheduled from the shell, so they exist on any tab
    // and are re-scheduled whenever the gameweek data refreshes.
    ref.listen<AsyncValue<FGameweek?>>(
      openGameweekProvider,
      (_, next) {
        final gw = next.asData?.value;
        if (gw != null && !PushService.instance.active) {
          NotificationService.instance.scheduleDeadline(gw);
        }
      },
    );

    ref.listen<AsyncValue<GwResult?>>(
      latestGwResultProvider,
      (_, next) {
        final result = next.asData?.value;
        if (result != null && !PushService.instance.active) {
          NotificationService.instance
              .notifyResult(result.gameweek, result.totalPoints);
        }
      },
    );

    ref.listen<AsyncValue<AppRelease?>>(
      pendingUpdateProvider,
      (_, next) {
        final release = next.asData?.value;
        if (release != null) {
          NotificationService.instance.notifyRelease(release);
        }
      },
    );

    return const SizedBox.shrink();
  }
}
