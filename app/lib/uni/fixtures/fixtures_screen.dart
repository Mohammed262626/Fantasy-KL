import 'package:flutter/material.dart';

import '../widgets.dart';

/// Fixtures — gameweek arrows + matches grouped by date.
/// Built in step 5; the frame is wired now.
class FixturesScreen extends StatelessWidget {
  const FixturesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return UniPage(
      title: 'Fixtures',
      subtitle: 'Matches by gameweek',
      child: const UniStub(
        icon: Icons.calendar_month_outlined,
        title: 'Fixtures',
        message:
            'Gameweek selector with arrows and match days grouped by date, with kickoff times or final scores — step 5.',
        step: 5,
      ),
    );
  }
}