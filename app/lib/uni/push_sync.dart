import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/push.dart';
import 'router.dart';
import 'widgets.dart';

/// Maps a route coming from the server (old app paths included) to a location
/// inside the university app. Unknown routes fall back to the home tab.
String uniRouteFor(String route) {
  switch (route.trim()) {
    case '/pitch':
    case '/team':
    case '/home':
      return '/';
    case '/standings':
    case '/league':
    case '/leagues':
      return '/leagues';
    case '/fixtures':
    case '/matches':
      return '/fixtures';
    case '/feed':
    case '/notifications':
      return '/feed';
    case '/more':
    case '/settings':
      return '/more';
    case '/admin':
      return '/admin';
    default:
      return '/';
  }
}

/// Bridges Firebase Cloud Messaging into the university app:
/// * keeps this device's token registered against the signed-in manager,
/// * deep-links a notification tap to the matching screen,
/// * shows a foreground message as a tappable toast.
///
/// Renders [child] unchanged and is a no-op when Firebase is not configured
/// (see [PushService]).
class UniPushSync extends ConsumerStatefulWidget {
  const UniPushSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UniPushSync> createState() => _UniPushSyncState();
}

class _UniPushSyncState extends ConsumerState<UniPushSync> {
  StreamSubscription<AuthState>? _authSub;
  StreamSubscription<String>? _routeSub;
  StreamSubscription<PushNotice>? _msgSub;

  void _open(String route) {
    final location = uniRouteFor(route);
    final router = ref.read(uniRouterProvider);
    router.go(location);
  }

  @override
  void initState() {
    super.initState();
    // (Re)register the device token whenever a session appears.
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      if (state.session != null) PushService.instance.ensureRegistered();
    });
    PushService.instance.ensureRegistered();

    // Taps on a system notification (app backgrounded/closed) arrive here.
    _routeSub = PushService.instance.routes.listen(_open);

    // A message that arrives while the app is open becomes a tappable toast.
    _msgSub = PushService.instance.messages.listen((notice) {
      if (!mounted) return;
      showUniToast(
        context,
        notice.title,
        onTap: () => _open(notice.route),
      );
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _routeSub?.cancel();
    _msgSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
