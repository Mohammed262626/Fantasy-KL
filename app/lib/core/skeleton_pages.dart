import 'package:flutter/material.dart';

import 'skeleton.dart';
import 'theme.dart';

const _pad = EdgeInsets.fromLTRB(14, 12, 14, 20);

Widget _rowCard(double height) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SkeletonBox(height: height, radius: 12),
    );

Widget _statRow() => Row(
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          const Expanded(child: SkeletonBox(height: 62, radius: 12)),
        ],
      ],
    );

Widget _header() => const Row(
      children: [
        SkeletonCircle(size: 44),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonLine(width: 130, height: 14),
              SizedBox(height: 6),
              SkeletonLine(width: 80, height: 10),
            ],
          ),
        ),
        SkeletonBox(width: 52, height: 24, radius: 8),
      ],
    );

/// Home dashboard: header, deadline, stats, result, fixtures.
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return KamsaSkeleton(
      child: ListView(
        padding: _pad,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          _header(),
          const SizedBox(height: 16),
          const SkeletonBox(height: 52, radius: 12),
          const SizedBox(height: 14),
          _statRow(),
          const SizedBox(height: 14),
          const SkeletonBox(height: 112, radius: 12),
          const SizedBox(height: 20),
          const SkeletonLine(width: 110, height: 12),
          const SizedBox(height: 10),
          _rowCard(62),
          _rowCard(62),
          _rowCard(62),
        ],
      ),
    );
  }
}

/// Pitch: header, tabs, deadline, formation board, bench, save.
class PitchSkeleton extends StatelessWidget {
  const PitchSkeleton({super.key});

  Widget _lineOf(int count) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            const SkeletonBox(width: 46, height: 52, radius: 10),
          ],
        ],
      );

  @override
  Widget build(BuildContext context) {
    return KamsaSkeleton(
      child: ListView(
        padding: _pad,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          Row(
            children: const [
              SkeletonCircle(size: 38),
              SizedBox(width: 10),
              Expanded(child: SkeletonLine(width: 120, height: 14)),
              SkeletonBox(width: 70, height: 26, radius: 8),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: const [
              Expanded(child: SkeletonBox(height: 32, radius: 8)),
              SizedBox(width: 6),
              Expanded(child: SkeletonBox(height: 32, radius: 8)),
              SizedBox(width: 6),
              Expanded(child: SkeletonBox(height: 32, radius: 8)),
            ],
          ),
          const SizedBox(height: 10),
          const SkeletonBox(height: 44, radius: 12),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 18),
            decoration: BoxDecoration(
              color: K.row,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                _lineOf(1),
                const SizedBox(height: 18),
                _lineOf(4),
                const SizedBox(height: 18),
                _lineOf(4),
                const SizedBox(height: 18),
                _lineOf(2),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const SkeletonLine(width: 90, height: 11),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                const SkeletonBox(width: 46, height: 46, radius: 10),
              ],
            ],
          ),
          const SizedBox(height: 18),
          const SkeletonBox(height: 48, radius: 12),
        ],
      ),
    );
  }
}

/// Transfers: ribbon, search, filters, market rows.
class TransfersSkeleton extends StatelessWidget {
  const TransfersSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return KamsaSkeleton(
      child: ListView(
        padding: _pad,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          Row(
            children: const [
              Expanded(child: SkeletonBox(height: 44, radius: 10)),
              SizedBox(width: 8),
              Expanded(child: SkeletonBox(height: 44, radius: 10)),
            ],
          ),
          const SizedBox(height: 10),
          const SkeletonBox(height: 36, radius: 10),
          const SizedBox(height: 10),
          const SkeletonBox(height: 30, radius: 8),
          const SizedBox(height: 12),
          const SkeletonBox(height: 30, radius: 8),
          const SizedBox(height: 12),
          _rowCard(54),
          _rowCard(54),
          _rowCard(54),
          _rowCard(54),
          _rowCard(54),
          _rowCard(54),
        ],
      ),
    );
  }
}

/// Standings: header, batch segments, table rows, footer.
class StandingsSkeleton extends StatelessWidget {
  const StandingsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return KamsaSkeleton(
      child: ListView(
        padding: _pad,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          const SkeletonBox(height: 64, radius: 12),
          const SizedBox(height: 12),
          const SkeletonBox(height: 32, radius: 8),
          const SizedBox(height: 12),
          const SkeletonBox(height: 24, radius: 6),
          const SizedBox(height: 6),
          _rowCard(46),
          _rowCard(46),
          _rowCard(46),
          _rowCard(46),
          _rowCard(46),
          _rowCard(46),
          _rowCard(46),
          const SizedBox(height: 10),
          const SkeletonLine(width: 150, height: 10),
        ],
      ),
    );
  }
}

/// Profile / settings: identity, stats, action tiles, about card.
class ProfileSkeleton extends StatelessWidget {
  const ProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return KamsaSkeleton(
      child: ListView(
        padding: const EdgeInsets.all(16),
        physics: const NeverScrollableScrollPhysics(),
        children: [
          const SkeletonBox(height: 150, radius: 16),
          const SizedBox(height: 16),
          const SkeletonBox(height: 64, radius: 12),
          const SizedBox(height: 16),
          _rowCard(52),
          _rowCard(52),
          _rowCard(52),
          const SizedBox(height: 16),
          const SkeletonBox(height: 92, radius: 12),
        ],
      ),
    );
  }
}

/// Rules: only the DB-driven scoring rows.
class RulesSkeleton extends StatelessWidget {
  const RulesSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return KamsaSkeleton(
      child: Column(
        children: [
          _rowCard(44),
          _rowCard(44),
          _rowCard(44),
          _rowCard(44),
        ],
      ),
    );
  }
}