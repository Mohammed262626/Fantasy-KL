import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'notifications.dart';
import 'paper_theme.dart';
import 'push.dart';

/// Sits under the update banner: shows in-app push messages as a paper slip
/// and routes taps to the right screen. Renders nothing when idle.
class PushSync extends StatefulWidget {
  const PushSync({super.key});

  @override
  State<PushSync> createState() => _PushSyncState();
}

class _PushSyncState extends State<PushSync> {
  StreamSubscription<PushNotice>? _msgSub;
  StreamSubscription<String>? _routeSub;
  StreamSubscription<String>? _tapSub;
  PushNotice? _current;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _msgSub = PushService.instance.messages.listen((notice) {
      if (!mounted) return;
      setState(() => _current = notice);
      _hide?.cancel();
      _hide = Timer(const Duration(seconds: 6), () {
        if (mounted) setState(() => _current = null);
      });
    });
    _routeSub = PushService.instance.routes.listen((route) {
      if (!mounted || route.isEmpty) return;
      context.go(route);
    });
    // tapping a *local* notification (release / results) opens its screen too
    _tapSub = NotificationService.instance.taps.stream.listen((route) {
      if (!mounted || route.isEmpty) return;
      context.go(route);
    });
  }

  @override
  void dispose() {
    _hide?.cancel();
    _msgSub?.cancel();
    _routeSub?.cancel();
    _tapSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: _current == null ? const SizedBox(width: double.infinity) : _slip(_current!),
    );
  }

  Widget _slip(PushNotice notice) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      decoration: paperCard(radius: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            setState(() => _current = null);
            if (notice.route.isNotEmpty) context.go(notice.route);
          },
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 5, color: P.rust),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 8, 9),
                    child: Row(
                      children: [
                        PIcon(PIconType.bell, size: 16, color: P.green),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(notice.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: pTitle(12.5)),
                              if (notice.body.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(notice.body,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: pBody(11, color: P.inkSoft, height: 1.35)),
                              ],
                            ],
                          ),
                        ),
                        GestureDetector(
                          onTap: () => setState(() => _current = null),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Text('✕', style: pLabel(13, color: P.muted)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}