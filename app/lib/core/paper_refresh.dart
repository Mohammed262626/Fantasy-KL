import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/pitch/pitch_providers.dart';
import 'invalidate.dart';
import 'paper_theme.dart';

/// Pull-to-refresh in the paper identity: a cream ring on an ink circular
/// plate, no glow.
class PaperRefresh extends StatelessWidget {
  const PaperRefresh({super.key, required this.onRefresh, required this.child});

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: P.ink,
      backgroundColor: P.paperShade,
      strokeWidth: 2.4,
      displacement: 28,
      child: child,
    );
  }
}

/// One pull updates every tab: delegates to the single invalidator so a
/// refresh can never fall behind the mutation sites again.
Future<void> refreshShared(WidgetRef ref) async {
  final entryId = ref.read(entryProvider).value?.id;
  await invalidateGameData(ref, entryId: entryId);
}

/// Physics that keep the pull gesture working even when the list is short.
const kPaperScrollPhysics = AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics());
