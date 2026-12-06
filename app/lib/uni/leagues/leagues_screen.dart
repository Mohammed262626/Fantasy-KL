import 'package:flutter/material.dart';

import '../widgets.dart';

/// Leagues — Private / Public tabs, create/join, league standings.
/// Built in step 5; the frame is wired now.
class LeaguesScreen extends StatelessWidget {
  const LeaguesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return UniPage(
      title: 'Leagues',
      subtitle: 'Private & public competitions',
      child: const UniStub(
        icon: Icons.emoji_events_outlined,
        title: 'Leagues',
        message:
            'Private / Public tabs, your rank, create and join by code, plus league standings tables — step 5.',
        step: 5,
      ),
    );
  }
}