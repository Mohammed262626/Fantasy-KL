import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/player_avatar.dart';
import '../../l10n/app_strings.dart';
import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

/// Colour for a position badge (GK / DEF / MID / FWD).
Color uniPosColor(String pos) => switch (pos) {
  'GK' => Uni.gold,
  'DEF' => Uni.blue,
  'MID' => Uni.green,
  'FWD' => Uni.warn,
  _ => Uni.dim,
};

/// More > Status — the gameweek's story, computed server-side (0048).
/// Cards render loading / empty / error states and never compute stats here.
class StatusTab extends ConsumerStatefulWidget {
  const StatusTab({super.key});

  @override
  ConsumerState<StatusTab> createState() => _StatusTabState();
}

class _StatusTabState extends ConsumerState<StatusTab> {
  int _newsLimit = 12;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final gw = ref.watch(uniStatusGameweekProvider);

    return gw.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => _errorState(s),
      data: (gw) {
        if (gw == null) {
          return _emptyState(s, Icons.insights_rounded);
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 2, 14, 24),
          children: [
            _gwSelector(s, gw),
            _pointsCard(s, gw),
            _financeCard(s, gw),
            _gwStatusCard(s, gw),
            _gwSummaryCard(s, gw),
            _trendsCard(s, gw, outgoing: false),
            _trendsCard(s, gw, outgoing: true),
            _topPlayersCard(s, gw),
            _squadValuesCard(s, gw),
            _bestLeaguesCard(s, gw),
            _injuryNewsCard(s, gw),
            _newPlayersCard(s, gw),
          ],
        );
      },
    );
  }

  // -------------------------------------------------------------- 0. selector

  /// Pick any gameweek. The server decides the default (see
  /// `uniStatusDefaultGwIdProvider`); this only overrides it for the session.
  Widget _gwSelector(AppStrings s, UniGameweek gw) {
    final gws = ref.watch(uniGameweeksProvider).value ?? const <UniGameweek>[];
    final index = gws.indexWhere((g) => g.id == gw.id);
    void pick(String id) =>
        ref.read(uniStatusGwIdProvider.notifier).state = id;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: Uni.card(color: Uni.surface2),
      child: Row(
        children: [
          IconButton(
            tooltip: s.t('Previous gameweek'),
            onPressed: index > 0 ? () => pick(gws[index - 1].id) : null,
            icon: const Icon(Icons.chevron_left_rounded, size: 24),
          ),
          Expanded(
            child: PopupMenuButton<String>(
              tooltip: s.t('Choose gameweek'),
              initialValue: gw.id,
              position: PopupMenuPosition.under,
              color: Uni.surface3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Uni.line),
              ),
              onSelected: pick,
              itemBuilder: (ctx) => [
                for (final g in gws)
                  PopupMenuItem<String>(
                    value: g.id,
                    height: 40,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${s.t('Gameweek')} ${g.number}',
                            style: Uni.body(
                              13,
                              color: g.id == gw.id ? Uni.accent : Uni.text,
                            ),
                          ),
                        ),
                        if (g.id == gw.id)
                          Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: Uni.accent,
                          ),
                      ],
                    ),
                  ),
              ],
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${s.t('Gameweek')} ${gw.number}',
                          style: Uni.title(15)),
                      const SizedBox(width: 3),
                      Icon(Icons.expand_more_rounded, size: 18, color: Uni.dim),
                    ],
                  ),
                  Text(
                    gw.isFinished
                        ? s.t('Finished')
                        : gw.isLive
                        ? s.t('Live')
                        : gw.isCurrent
                        ? s.t('Open window')
                        : s.t('Upcoming'),
                    style: Uni.body(9.5, color: Uni.faint),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: s.t('Next gameweek'),
            onPressed: index >= 0 && index < gws.length - 1
                ? () => pick(gws[index + 1].id)
                : null,
            icon: const Icon(Icons.chevron_right_rounded, size: 24),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- 1. points

  Widget _pointsCard(AppStrings s, UniGameweek gw) {
    final async = ref.watch(uniManagerStatusProvider(gw.id));
    return _Card(
      title: s.t('Points / Rankings'),
      onOpen: () => _openStandingsSheet(s),
      child: _async(
        s,
        async,
        (st) => st == null
            ? _nothing(s)
            : _rows([
                _kv(s.t('Gameweek points'), '${st.gwPoints}'),
                _kv(s.t('Overall points'), '${st.overallPoints}'),
                _kv(s.t('Gameweek rank'), '${st.gwRank}'),
                _kv(s.t('Overall rank'), '${st.overallRank}'),
                _kv(s.t('Total players'), '${st.totalManagers}'),
                _kv(
                  s.t('Team ID'),
                  st.teamId.isEmpty
                      ? '—'
                      : st.teamId.split('-').first.toUpperCase(),
                ),
              ]),
      ),
    );
  }

  // --------------------------------------------------------------- 2. finance

  Widget _financeCard(AppStrings s, UniGameweek gw) {
    final async = ref.watch(uniManagerStatusProvider(gw.id));
    return _Card(
      title: s.t('Transfers / Finance'),
      child: _async(
        s,
        async,
        (st) => st == null
            ? _nothing(s)
            : _rows([
                _kv(s.t('Transfers this gameweek'), '${st.gwTransfers}'),
                _kv(s.t('Total transfers'), '${st.totalTransfers}'),
                _kv(s.t('Free transfers'), '${st.freeTransfers}'),
                _kv(s.t('Squad value'), s.money(st.squadValue)),
                _kv(s.t('In the bank'), s.money(st.bank)),
                _kv(s.t('Total value'), s.money(st.totalValue)),
              ]),
      ),
    );
  }

  // ----------------------------------------------------------- 3. gw status

  Widget _gwStatusCard(AppStrings s, UniGameweek gw) {
    final async = ref.watch(uniGameweekDaysProvider(gw.id));
    return _Card(
      title: s.gwStatusTitle(gw.number),
      child: _async(
        s,
        async,
        (days) => days.isEmpty
            ? _nothing(s)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _thead([
                    (s.t('Day'), 3),
                    (s.t('Status'), 2),
                  ]),
                  for (final d in days) ...[
                    const Divider(height: 1),
                    _tableRow(
                      left: s.dayMonth(d.day),
                      right: _statusText(s, d.status),
                      sub: '${d.matches} ${s.t('Matches')}',
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  // ----------------------------------------------------------- 4. gw summary

  Widget _gwSummaryCard(AppStrings s, UniGameweek gw) {
    final summary = ref.watch(uniGwSummaryProvider(gw.id));
    final hub = ref.watch(uniGwHubProvider(gw.id));
    final made = ref.watch(uniGwTransfersMadeProvider(gw.id));

    Widget value<T>(AsyncValue<T> a, String Function(T) f) => a.when(
      loading: () => const SizedBox(
        width: 12,
        height: 12,
        child: CircularProgressIndicator(strokeWidth: 1.6),
      ),
      error: (_, _) => Text('—', style: Uni.num(12, color: Uni.faint)),
      data: (v) => Text(f(v), style: Uni.num(12)),
    );

    String hubName(Map<String, UniGwHubEntry> m, String kind) {
      final e = m[kind];
      if (e == null) return '—';
      return '${e.player.name} (${e.player.count})';
    }

    return _Card(
      title: s.gwSummaryTitle(gw.number),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _rows([
            _kvWidget(
              s.t('Highest score'),
              value(
                summary,
                (v) => v?.topPoints == null ? '—' : '${v!.topPoints}',
              ),
            ),
            _kvWidget(
              s.t('Average score'),
              value(
                summary,
                (v) => v?.avgPoints == null
                    ? '—'
                    : v!.avgPoints!.toStringAsFixed(1),
              ),
            ),
            _kvWidget(
              s.t('Most selected'),
              value(hub, (m) => hubName(m, 'selected')),
            ),
            _kvWidget(
              s.t('Most captained'),
              value(hub, (m) => hubName(m, 'captained')),
            ),
            _kvWidget(
              s.t('Most vice-captained'),
              value(hub, (m) => hubName(m, 'vice')),
            ),
            _kvWidget(
              s.t('Transfers made'),
              value(made, (v) => '$v'),
            ),
          ]),
          const SizedBox(height: 12),
          InkWell(
            onTap: () => _openTotwSheet(s, gw),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                color: Uni.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Uni.accent.withValues(alpha: 0.45)),
              ),
              alignment: Alignment.center,
              child: Text(
                s.gwTeamOfWeek(gw.number),
                style: Uni.title(12, color: Uni.accent),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------- 5/6. trends

  Widget _trendsCard(AppStrings s, UniGameweek gw, {required bool outgoing}) {
    final async = ref.watch(
      uniGwTransferTrendsProvider((gwId: gw.id, outgoing: outgoing, limit: 5)),
    );
    return _Card(
      title: s.gwTransfersTitle(outgoing),
      onOpen: () => _openTrendsSheet(s, gw, outgoing: outgoing),
      child: _async(
        s,
        async,
        (list) => list.isEmpty
            ? _nothing(s)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _thead([
                    (s.t('Player'), 5),
                    (s.t('Price'), 2),
                    (outgoing ? 'TO' : 'TI', 1),
                  ]),
                  for (final p in list) ...[
                    const Divider(height: 1),
                    _PlayerTile(
                      player: p,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 48,
                            child: Text(
                              s.money(p.price),
                              textAlign: TextAlign.end,
                              style: Uni.num(10.5),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 34,
                            child: Text(
                              '${p.count}',
                              textAlign: TextAlign.end,
                              style: Uni.num(10.5, color: Uni.accent),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  // ---------------------------------------------------------- 7. top players

  Widget _topPlayersCard(AppStrings s, UniGameweek gw) {
    final async = ref.watch(uniTopPlayersByGwProvider(8));
    final current = ref.watch(uniCurrentGameweekProvider).value;
    return _Card(
      title: s.t('Top players by gameweek'),
      child: _async(
        s,
        async,
        (list) {
          final next = current != null && !current.isFinished && !current.isLive
              ? current.number
              : null;
          if (list.isEmpty && next == null) return _nothing(s);
          return SizedBox(
            height: 116,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final p in list)
                  _TopPlayerTile(
                    player: p,
                    plate: s.gwTopPlayerPlate(p.number, p.count),
                  ),
                if (next != null) _NextGwTile(label: s.t('Next gameweek'), gw: next),
              ],
            ),
          );
        },
      ),
    );
  }

  // ------------------------------------------------------- 8. squad values

  Widget _squadValuesCard(AppStrings s, UniGameweek gw) {
    final async = ref.watch(uniSquadValuesProvider(5));
    return _Card(
      title: s.t('Most valuable teams'),
      onOpen: () => _openSquadValuesSheet(s),
      child: _async(
        s,
        async,
        (list) => list.isEmpty
            ? _nothing(s)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < list.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    _tableRow(
                      left: '${list[i].rank}',
                      middle: list[i].teamName,
                      right: s.money(list[i].value),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  // --------------------------------------------------------- 9. best leagues

  Widget _bestLeaguesCard(AppStrings s, UniGameweek gw) {
    final async = ref.watch(uniBestLeaguesProvider(5));
    return _Card(
      title: s.t('Best leagues'),
      onOpen: () => _openBestLeaguesSheet(s),
      child: _async(
        s,
        async,
        (list) => list.isEmpty
            ? _nothing(s)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _thead([
                    (s.t('Rank'), 1),
                    (s.t('Team'), 4),
                    (s.t('Average'), 2),
                  ]),
                  for (final l in list) ...[
                    const Divider(height: 1),
                    _tableRow(
                      left: '${l.rank}',
                      middle: '${l.leagueName} (${l.members})',
                      right: l.avgPoints.toStringAsFixed(1),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  // --------------------------------------------------------- 10. injury news

  Widget _injuryNewsCard(AppStrings s, UniGameweek gw) {
    final async = ref.watch(uniInjuryNewsProvider(_newsLimit));
    return _Card(
      title: s.t('Injury news'),
      child: _async(
        s,
        async,
        (list) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (list.isEmpty)
              _nothing(s)
            else
              for (final n in list) ...[
                if (n != list.first) const Divider(height: 1),
                _NewsRow(item: n),
              ],
            if (list.length >= _newsLimit)
              _loadMore(s, () => setState(() => _newsLimit += 20)),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------- 11. new players

  Widget _newPlayersCard(AppStrings s, UniGameweek gw) {
    final async = ref.watch(uniNewPlayersProvider(8));
    return _Card(
      title: s.t('Newly added players'),
      onOpen: () => _openNewPlayersSheet(s),
      child: _async(
        s,
        async,
        (list) => list.isEmpty
            ? _nothing(s, alt: s.t('No players added yet.'))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < list.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    _PlayerTile(
                      player: list[i],
                      trailing: Text(s.money(list[i].price), style: Uni.num(10.5)),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  // ----------------------------------------------------------------- sheets

  void _openStandingsSheet(AppStrings s) {
    showUniSheet<void>(
      context: context,
      builder: (ctx) => UniSheetFrame(
        title: s.t('Overall rank'),
        subtitle: s.t('Points / Rankings'),
        content: Consumer(
          builder: (ctx, ref, _) => _sheetAsync(
            s,
            ref.watch(uniGeneralStandingsProvider),
            (list) => Column(
              children: [
                for (final r in list) ...[
                  if (r != list.first) const Divider(height: 1),
                  _tableRow(
                    left: '${r.rank}',
                    middle: r.teamName,
                    right: '${r.totalPoints}',
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openTrendsSheet(AppStrings s, UniGameweek gw, {required bool outgoing}) {
    showUniSheet<void>(
      context: context,
      builder: (ctx) => UniSheetFrame(
        title: s.gwTransfersTitle(outgoing),
        subtitle: s.gwSummaryTitle(gw.number),
        content: Consumer(
          builder: (ctx, ref, _) => _sheetAsync(
            s,
            ref.watch(
              uniGwTransferTrendsProvider((
                gwId: gw.id,
                outgoing: outgoing,
                limit: 25,
              )),
            ),
            (list) => Column(
              children: [
                for (final p in list) ...[
                  if (p != list.first) const Divider(height: 1),
                  _PlayerTile(
                    player: p,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(s.money(p.price), style: Uni.num(10.5)),
                        const SizedBox(width: 10),
                        Text('${p.count}', style: Uni.num(10.5, color: Uni.accent)),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openTotwSheet(AppStrings s, UniGameweek gw) {
    showUniSheet<void>(
      context: context,
      builder: (ctx) => UniSheetFrame(
        title: s.gwTeamOfWeek(gw.number),
        subtitle: s.t('Team of the Week'),
        content: Consumer(
          builder: (ctx, ref, _) => _sheetAsync(
            s,
            ref.watch(uniTeamOfWeekProvider(gw.id)),
            (list) => Column(
              children: [
                for (final p in list) ...[
                  if (p != list.first) const Divider(height: 1),
                  _PlayerTile(
                    player: UniStatusPlayer(
                      playerId: p.playerId,
                      name: p.name,
                      position: p.position,
                      clubShort: p.clubShort,
                    ),
                    star: true,
                    trailing: Text('${p.points}', style: Uni.num(11, color: Uni.accent)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openSquadValuesSheet(AppStrings s) {
    showUniSheet<void>(
      context: context,
      builder: (ctx) => UniSheetFrame(
        title: s.t('Most valuable teams'),
        content: Consumer(
          builder: (ctx, ref, _) => _sheetAsync(
            s,
            ref.watch(uniSquadValuesProvider(30)),
            (list) => Column(
              children: [
                for (final v in list) ...[
                  if (v != list.first) const Divider(height: 1),
                  _tableRow(
                    left: '${v.rank}',
                    middle: v.teamName,
                    right: s.money(v.value),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openBestLeaguesSheet(AppStrings s) {
    showUniSheet<void>(
      context: context,
      builder: (ctx) => UniSheetFrame(
        title: s.t('Best leagues'),
        subtitle: s.t('Average'),
        content: Consumer(
          builder: (ctx, ref, _) => _sheetAsync(
            s,
            ref.watch(uniBestLeaguesProvider(30)),
            (list) => Column(
              children: [
                for (final l in list) ...[
                  if (l != list.first) const Divider(height: 1),
                  _tableRow(
                    left: '${l.rank}',
                    middle: '${l.leagueName} (${l.members})',
                    right: l.avgPoints.toStringAsFixed(1),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openNewPlayersSheet(AppStrings s) {
    showUniSheet<void>(
      context: context,
      builder: (ctx) => UniSheetFrame(
        title: s.t('Newly added players'),
        content: Consumer(
          builder: (ctx, ref, _) => _sheetAsync(
            s,
            ref.watch(uniNewPlayersProvider(40)),
            (list) => Column(
              children: [
                for (final p in list) ...[
                  if (p != list.first) const Divider(height: 1),
                  _PlayerTile(
                    player: p,
                    trailing: Text(s.money(p.price), style: Uni.num(10.5)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- helpers

  Widget _async<T>(
    AppStrings s,
    AsyncValue<T> value,
    Widget Function(T) data,
  ) => value.when(
    loading: () => const Padding(
      padding: EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    ),
    error: (_, _) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 16, color: Uni.warn),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              s.t('Could not load this card.'),
              style: Uni.body(11.5, color: Uni.dim),
            ),
          ),
        ],
      ),
    ),
    data: data,
  );

  Widget _sheetAsync<T>(
    AppStrings s,
    AsyncValue<T> value,
    Widget Function(T) data,
  ) => value.when(
    loading: () => const Padding(
      padding: EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    ),
    error: (_, _) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Text(
        s.t('Could not load this card.'),
        style: Uni.body(12, color: Uni.dim),
      ),
    ),
    data: data,
  );

  Widget _rows(List<Widget> rows) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < rows.length; i++) ...[
        if (i > 0) const Divider(height: 1),
        rows[i],
      ],
    ],
  );

  Widget _kv(String label, String value) =>
      _kvWidget(label, Text(value, style: Uni.num(12)));

  Widget _kvWidget(String label, Widget value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(
      children: [
        Expanded(child: Text(label, style: Uni.body(12, color: Uni.dim))),
        DefaultTextStyle.merge(
          textAlign: TextAlign.end,
          style: Uni.num(12),
          child: value,
        ),
      ],
    ),
  );

  Widget _thead(List<(String, int)> cols) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Row(
      children: [
        for (var i = 0; i < cols.length; i++)
          Expanded(
            flex: cols[i].$2,
            child: Text(
              cols[i].$1.toUpperCase(),
              textAlign: i == cols.length - 1
                  ? TextAlign.end
                  : TextAlign.start,
              style: Uni.num(8.5, color: Uni.faint, weight: FontWeight.w800),
            ),
          ),
      ],
    ),
  );

  Widget _tableRow({
    required String left,
    String? middle,
    required String right,
    String? sub,
  }) {
    final leftWidget = middle == null
        ? Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(left, style: Uni.body(12)),
                if (sub != null)
                  Text(sub, style: Uni.body(9.5, color: Uni.faint)),
              ],
            ),
          )
        : SizedBox(
            width: 26,
            child: Text(left, style: Uni.num(11.5, color: Uni.dim)),
          );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          leftWidget,
          if (middle != null) ...[
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    middle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Uni.body(12),
                  ),
                  if (sub != null)
                    Text(sub, style: Uni.body(9.5, color: Uni.faint)),
                ],
              ),
            ),
          ],
          const SizedBox(width: 8),
          Text(right, style: Uni.num(11.5)),
        ],
      ),
    );
  }

  String _statusText(AppStrings s, String status) => switch (status) {
    'finished' => s.t('Finished'),
    'provisional' => s.t('Provisional'),
    _ => s.t('Upcoming'),
  };

  Widget _nothing(AppStrings s, {String? alt}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Text(
      alt ?? s.t('Nothing here yet.'),
      style: Uni.body(11.5, color: Uni.faint),
    ),
  );

  Widget _loadMore(AppStrings s, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 11),
        alignment: Alignment.center,
        child: Text(
          s.t('Load more'),
          style: Uni.title(12, color: Uni.accent),
        ),
      ),
    ),
  );

  Widget _emptyState(AppStrings s, IconData icon) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: Uni.faint),
          const SizedBox(height: 12),
          Text(s.t('Nothing here yet.'), style: Uni.body(12.5, color: Uni.dim)),
        ],
      ),
    ),
  );

  Widget _errorState(AppStrings s) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline_rounded, size: 40, color: Uni.warn),
          const SizedBox(height: 12),
          Text(
            s.t('Could not load this card.'),
            textAlign: TextAlign.center,
            style: Uni.body(12.5, color: Uni.dim),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => ref.invalidate(uniGameweeksProvider),
            child: Text(s.t('Retry')),
          ),
        ],
      ),
    ),
  );
}

// -------------------------------------------------------------- card frame

class _Card extends StatelessWidget {
  const _Card({required this.title, this.onOpen, required this.child});

  final String title;
  final VoidCallback? onOpen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: Uni.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(14, 10, onOpen == null ? 14 : 4, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Uni.title(12, color: Uni.accent),
                  ),
                ),
                if (onOpen != null)
                  IconButton(
                    tooltip: title,
                    visualDensity: VisualDensity.compact,
                    onPressed: onOpen,
                    icon: Icon(
                      Icons.arrow_forward_rounded,
                      size: 17,
                      color: Uni.dim,
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            child: child,
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- player row

class _PlayerTile extends StatelessWidget {
  const _PlayerTile({
    required this.player,
    this.trailing,
    this.star = false,
    this.status = 'available',
  });

  final UniStatusPlayer player;
  final Widget? trailing;
  final bool star;
  final String status;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          _Shirt(
            position: player.position,
            clubShort: player.clubShort,
            status: status,
            star: star,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  player.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Uni.title(12.5),
                ),
                const SizedBox(height: 2),
                Text(
                  '| ${player.clubShort}',
                  style: Uni.body(9.5, color: Uni.faint),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

class _NewsRow extends StatelessWidget {
  const _NewsRow({required this.item});

  final UniNewsItem item;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final reason = item.reason;
    return _PlayerTile(
      player: UniStatusPlayer(
        playerId: item.playerId,
        name: item.name,
        position: item.position,
        clubShort: item.clubShort,
      ),
      status: item.status,
      trailing: SizedBox(
        width: 150,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              uniStatusLabel(s, item.status),
              style: Uni.num(10.5, color: uniStatusColor(item.status)),
            ),
            if (reason != null || item.returnGameweek != null) ...[
              const SizedBox(height: 3),
              UniAvailabilityLine(
                status: item.status,
                reason: reason,
                returnGameweek: item.returnGameweek,
                textSize: 10,
                alignEnd: true,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- shirt tile

class _Shirt extends StatelessWidget {
  const _Shirt({
    required this.position,
    required this.clubShort,
    this.status = 'available',
    this.star = false,
    this.width = 30,
    this.height = 32,
  });

  final String position;
  final String clubShort;
  final String status;
  final bool star;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final digits = RegExp(r'\d+').firstMatch(clubShort)?.group(0);
    final (body, sleeve, num) = Uni.kit(int.tryParse(digits ?? '') ?? -1);
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: JerseyPainter(
                color: body,
                sleeveColor: sleeve,
                number: digits,
                numberColor: num,
              ),
            ),
          ),
          Positioned(
            bottom: -3,
            left: -4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
              decoration: BoxDecoration(
                color: uniPosColor(position).withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(
                position,
                style: Uni.num(7, color: Colors.black, weight: FontWeight.w800),
              ),
            ),
          ),
          if (status != 'available')
            Positioned(
              top: -4,
              right: -5,
              child: Icon(
                uniStatusIcon(status),
                size: 14,
                color: uniStatusColor(status),
              ),
            ),
          if (star)
            Positioned(
              top: -5,
              left: -5,
              child: Icon(Icons.star_rounded, size: 14, color: Uni.gold),
            ),
        ],
      ),
    );
  }
}

class _TopPlayerTile extends StatelessWidget {
  const _TopPlayerTile({required this.player, required this.plate});

  final UniStatusPlayer player;
  final String plate;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 84,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Shirt(
              position: player.position,
              clubShort: player.clubShort,
              width: 46,
              height: 48,
            ),
            const SizedBox(height: 7),
            Text(
              player.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Uni.title(10.5),
            ),
            const SizedBox(height: 3),
            Text(
              plate,
              style: Uni.num(9, color: Uni.accent),
            ),
          ],
        ),
      ),
    );
  }
}

class _NextGwTile extends StatelessWidget {
  const _NextGwTile({required this.label, required this.gw});

  final String label;
  final int gw;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 104,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: Uni.surface2,
            borderRadius: BorderRadius.circular(Uni.rCardSm),
            border: Border.all(color: Uni.line),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.hourglass_empty_rounded, size: 20, color: Uni.faint),
              const SizedBox(height: 6),
              Text('$label $gw', style: Uni.body(10, color: Uni.dim)),
            ],
          ),
        ),
      ),
    );
  }
}
