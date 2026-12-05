import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/pitch/pitch_providers.dart';
import 'app_update.dart';
import 'invalidate.dart';
import 'notifications.dart';
import 'push.dart';

/// App lifecycle for the shell.
///
/// The app used to ignore resume/pause entirely: reminders were only armed on
/// a cold start, a release published while the app sat in the background was
/// never noticed, and stale data stayed on screen after hours away.
///
/// On **resume**: re-check releases (TTL-guarded), re-arm the deadline
/// reminders, and refresh game data that is older than [staleAfter].
/// While **paused**: nothing here — screens save their own drafts.
class AppLifecycleSync extends ConsumerStatefulWidget {
  const AppLifecycleSync({super.key, required this.child});

  final Widget child;

  static const staleAfter = Duration(minutes: 2);

  @override
  ConsumerState<AppLifecycleSync> createState() => _AppLifecycleSyncState();
}

class _AppLifecycleSyncState extends ConsumerState<AppLifecycleSync>
    with WidgetsBindingObserver {
  DateTime? _lastRefresh;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastRefresh = DateTime.now();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _onResumed();
    }
  }

  Future<void> _onResumed() async {
    if (_busy) return;
    _busy = true;
    try {
      // 1) a release may have been published while we were away
      ref.invalidate(appReleaseProvider);

      // 2) reminders survive a long background stint too
      final gw = await ref.read(openGameweekProvider.future).catchError((_) => null);
      if (gw != null && !PushService.instance.active) {
        unawaited(NotificationService.instance.scheduleDeadline(gw));
      }

      // 3) only reload data that actually had time to go stale
      final since = _lastRefresh;
      if (since == null || DateTime.now().difference(since) > AppLifecycleSync.staleAfter) {
        await invalidateGameData(ref, entryId: ref.read(entryProvider).value?.id);
        _lastRefresh = DateTime.now();
      }

      // the banner/listener must see the new value as well
      ref.invalidate(pendingUpdateProvider);
    } catch (e) {
      debugPrint('[lifecycle] resume refresh failed: $e');
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}