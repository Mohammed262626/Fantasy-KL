import 'package:flutter/material.dart';

import '../widgets.dart';

/// Feed — read-only admin posts and league news.
/// Built in step 5; the frame is wired now.
class FeedScreen extends StatelessWidget {
  const FeedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return UniPage(
      title: 'Feed',
      subtitle: 'News from the league',
      child: const UniStub(
        icon: Icons.dynamic_feed_outlined,
        title: 'Feed',
        message:
            'A read-only list of admin posts with text and optional images — step 5.',
        step: 5,
      ),
    );
  }
}