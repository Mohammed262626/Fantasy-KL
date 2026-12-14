import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';
import '../../l10n/app_strings.dart';

/// Admin > Players: filter, add, edit, delete, duplicate guard.
class AdminPlayersTab extends ConsumerStatefulWidget {
  const AdminPlayersTab({super.key});

  @override
  ConsumerState<AdminPlayersTab> createState() => _AdminPlayersTabState();
}

class _AdminPlayersTabState extends ConsumerState<AdminPlayersTab> {
  final _search = TextEditingController();
  String _query = '';
  final Set<String> _positions = {};
  final Set<String> _batchIds = {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _t(String key) => AppStrings.of(context).t(key);

  @override
  Widget build(BuildContext context) {
    final players = ref.watch(uniPlayersProvider).value ?? const <UniPlayer>[];
    final clubs = ref.watch(uniClubsProvider).value ?? const <UniClub>[];
    final q = _query.trim().toLowerCase();
    final list = players.where((p) {
      if (q.isNotEmpty && !p.name.toLowerCase().contains(q)) return false;
      if (_positions.isNotEmpty && !_positions.contains(p.position)) {
        return false;
      }
      if (_batchIds.isNotEmpty && !_batchIds.contains(p.clubId)) return false;
      return true;
    }).toList()
      ..sort((a, b) =>
          (a.club?.name ?? '').compareTo(b.club?.name ?? '') != 0
              ? (a.club?.name ?? '').compareTo(b.club?.name ?? '')
              : a.name.compareTo(b.name));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _query = v),
                  style: Uni.body(12.5),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: _t('Search players…'),
                    prefixIcon: const Icon(Icons.search, size: 18),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: clubs.isEmpty ? null : () => _edit(clubs, null),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(_t('Add')),
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 32,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            children: [
              _chip(_t('All positions'), _positions.isEmpty, () {
                setState(() => _positions.clear());
              }),
              for (final pos in const ['GK', 'DEF', 'MID', 'FWD'])
                _chip(pos, _positions.contains(pos), () {
                  setState(() {
                    if (!_positions.remove(pos)) _positions.add(pos);
                  });
                }),
            ],
          ),
        ),
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            children: [
              _chip(_t('All batches'), _batchIds.isEmpty, () {
                setState(() => _batchIds.clear());
              }),
              for (final c in clubs)
                _chip('B${_batchOf(c)}', _batchIds.contains(c.id), () {
                  setState(() {
                    if (!_batchIds.remove(c.id)) _batchIds.add(c.id);
                  });
                }),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
          child: Row(
            children: [
              Text('${list.length} ${_t('of')} ${players.length}',
                  style: Uni.num(9, color: Uni.faint)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text('${_t('Price')} 2.0 – 15.0',
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Uni.body(9, color: Uni.faint)),
                ),
              ),
              TextButton.icon(
                onPressed: players.isEmpty ? null : _priceChange,
                icon: const Icon(Icons.trending_up_rounded, size: 15),
                label: Text(_t('Price change'), style: Uni.body(10.5)),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = MediaQuery.sizeOf(context).width > 700;
              final columns = wide ? 2 : 1;
              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisExtent: 74,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 8,
                ),
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final p = list[i];
                  return _card(clubs, p);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _card(List<UniClub> clubs, UniPlayer p) {
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 7, 2, 7),
      decoration: Uni.card(
        color: p.isActive ? Uni.surface : Uni.surface.withValues(alpha: 0.6),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: (p.club?.color ?? Uni.green).withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                  color: (p.club?.color ?? Uni.green).withValues(alpha: 0.5)),
            ),
            child: Text(p.position, style: Uni.num(8, color: Uni.text)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Uni.title(11.5)),
                    ),
                    if (!p.isActive) ...[
                      const SizedBox(width: 4),
                      Text(_t('OFF'), style: Uni.num(7, color: Uni.warn)),
                    ],
                    if (p.hasFlag) ...[
                      const SizedBox(width: 4),
                      Text(
                        p.statusCode,
                        style: Uni.num(7, color: uniStatusColor(p.status)),
                      ),
                    ],
                  ],
                ),
                Text(
                  'B${_batchOf(p.club)} · £${p.price.toStringAsFixed(1)}m'
                  '${p.availabilityReason == null ? '' : ' · ${p.availabilityReason}'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Uni.body(9, color: Uni.dim),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: _t('Edit player'),
            visualDensity: VisualDensity.compact,
            onPressed: () => _edit(clubs, p),
            icon: Icon(Icons.edit_outlined, size: 17, color: Uni.dim),
          ),
          IconButton(
            tooltip: _t('Delete player'),
            visualDensity: VisualDensity.compact,
            onPressed: () => _delete(p),
            icon: Icon(Icons.delete_outline, size: 17, color: Uni.warn),
          ),
        ],
      ),
    );
  }

  static String _batchOf(UniClub? club) =>
      RegExp(r'\d+').firstMatch(club?.name ?? '')?.group(0) ?? '—';

  Widget _chip(String label, bool active, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: active ? Uni.accent.withValues(alpha: 0.14) : Uni.surface2,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
                color: active ? Uni.accent.withValues(alpha: 0.6) : Uni.line),
          ),
          child: Text(label,
              style: Uni.body(10,
                  color: active ? Uni.accent : Uni.dim,
                  weight: FontWeight.w600)),
        ),
      ),
    );
  }

  Future<void> _edit(List<UniClub> clubs, UniPlayer? player) async {
    final result = await showUniSheet<Map<String, dynamic>>(
      context: context,
      builder: (_) => _PlayerDialog(clubs: clubs, player: player),
    );
    if (result == null || !mounted) return;
    try {
      final db = Supabase.instance.client;
      if (player == null) {
        await db.from('uni_players').insert(result);
      } else {
        await db.from('uni_players').update(result).eq('id', player.id);
      }
      ref.invalidate(uniPlayersProvider);
      _snack(player == null ? _t('Player added.') : _t('Player updated.'));
    } on PostgrestException catch (e) {
      _snack(e.message.contains('price')
          ? _t('Price must be between 2.0 and 15.0.')
          : _t('Could not save the player.'));
    }
  }

  Future<void> _delete(UniPlayer p) async {
    final ok = await showUniConfirm(
      context,
      title: '${_t('Delete')} ${p.name}?',
      message: _t('This removes the player from the market permanently.'),
      confirmLabel: _t('Delete'),
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await Supabase.instance.client
          .from('uni_players')
          .delete()
          .eq('id', p.id);
      ref.invalidate(uniPlayersProvider);
      _snack(_t('Player deleted.'));
    } on PostgrestException catch (e) {
      _snack(e.code == '23503'
          ? _t('That player is in a squad; remove them there first.')
          : _t('Could not delete the player.'));
    }
  }

  void _snack(String text) {
    showUniToast(context, text);
  }

  /// Raise every active player's price by a chosen 5–20%, after a confirmation.
  /// The server clamps at the 15.0m ceiling and tells every manager.
  Future<void> _priceChange() async {
    final percent = await showUniSheet<double>(
      context: context,
      builder: (_) => const _PriceChangeDialog(),
    );
    if (percent == null || !mounted) return;

    final pct = percent.toStringAsFixed(0);
    final ok = await showUniConfirm(
      context,
      title: '${_t('Raise all prices by')} $pct%?',
      message: _t(
          'Every active player rises by this percentage, capped at 15.0m. Managers are notified.'),
      confirmLabel: _t('Apply'),
    );
    if (!ok || !mounted) return;

    try {
      final count = await Supabase.instance.client
          .rpc('uni_admin_apply_price_change', params: {'p_percent': percent});
      if (!mounted) return;
      ref.invalidate(uniPlayersProvider);
      _snack('${_t('Prices updated')} · $count ${_t('players')}');
    } on PostgrestException catch (e) {
      _snack(e.message.contains('percent')
          ? _t('Choose a percentage between 5 and 20.')
          : _t('Could not update prices.'));
    }
  }
}

/// A 5–20% slider for the bulk price rise. Pops the chosen percentage.
class _PriceChangeDialog extends StatefulWidget {
  const _PriceChangeDialog();

  @override
  State<_PriceChangeDialog> createState() => _PriceChangeDialogState();
}

class _PriceChangeDialogState extends State<_PriceChangeDialog> {
  double _percent = 10;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return UniSheetFrame(
      title: s.t('Price change'),
      subtitle: s.t('Raise every active player by a percentage.'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${_percent.toStringAsFixed(0)}%',
              textAlign: TextAlign.center,
              style: Uni.num(26, color: Uni.accent)),
          Slider(
            value: _percent,
            min: 5,
            max: 20,
            divisions: 15,
            label: '${_percent.toStringAsFixed(0)}%',
            activeColor: Uni.accent,
            onChanged: (v) => setState(() => _percent = v),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('5%', style: Uni.body(10, color: Uni.faint)),
              Text('20%', style: Uni.body(10, color: Uni.faint)),
            ],
          ),
          const SizedBox(height: 6),
          Text(s.t('Prices are capped at 15.0m and every manager is notified.'),
              style: Uni.body(10.5, color: Uni.dim)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.t('Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_percent),
          child: Text(s.t('Continue')),
        ),
      ],
    );
  }
}

class _PlayerDialog extends StatefulWidget {
  const _PlayerDialog({required this.clubs, this.player});

  final List<UniClub> clubs;
  final UniPlayer? player;

  @override
  State<_PlayerDialog> createState() => _PlayerDialogState();
}

class _PlayerDialogState extends State<_PlayerDialog> {
  late final TextEditingController _name;
  late final TextEditingController _price;
  late final TextEditingController _news;
  late final TextEditingController _note;
  late final TextEditingController _returnGw;
  late String _position;
  late String _clubId;
  late bool _active;
  late String _status;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.player;
    _name = TextEditingController(text: p?.name ?? '');
    _price = TextEditingController(
        text: (p?.price ?? 5.0).toStringAsFixed(1));
    _news = TextEditingController(text: p?.news ?? '');
    _note = TextEditingController(text: p?.statusNote ?? '');
    _returnGw =
        TextEditingController(text: p?.returnGameweek?.toString() ?? '');
    _position = p?.position ?? 'MID';
    _clubId = p?.clubId ?? widget.clubs.first.id;
    _active = p?.isActive ?? true;
    _status = p?.status ?? 'available';
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _news.dispose();
    _note.dispose();
    _returnGw.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final t = AppStrings.of(context).t;
    final name = _name.text.trim();
    final price = double.tryParse(_price.text.trim());
    if (name.length < 2) {
      setState(() => _error = t('Name is too short.'));
      return;
    }
    if (price == null || price < 2.0 || price > 15.0) {
      setState(() => _error = t('Price must be between 2.0 and 15.0.'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      var query = Supabase.instance.client
          .from('uni_players')
          .select('id')
          .ilike('name', name)
          .eq('club_id', _clubId)
          .eq('position', _position);
      final id = widget.player?.id;
      if (id != null) query = query.neq('id', id);
      final rows = await query.limit(1);
      if (!mounted) return;
      if (rows.isNotEmpty) {
        setState(() {
          _saving = false;
          _error = t('That name already exists in this batch and position.');
        });
        return;
      }
      final news = _news.text.trim();
      final note = _note.text.trim();
      final gw = _status == 'available'
          ? null
          : int.tryParse(_returnGw.text.trim());
      Navigator.of(context).pop({
        'name': name,
        'club_id': _clubId,
        'position': _position,
        'price': double.parse(price.toStringAsFixed(1)),
        'is_active': _active,
        'status': _status,
        'news': news.isEmpty ? null : news,
        'status_note': note.isEmpty ? null : note,
        'return_gameweek': gw,
      });
    } on PostgrestException {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = t('Could not check for duplicates. Try again.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return UniSheetFrame(
      title: widget.player == null ? s.t('Add player') : s.t('Edit player'),
      subtitle: widget.player == null
          ? s.t('Add a player to the market.')
          : s.t('Update this player.'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 40,
            style: Uni.body(13),
            decoration: InputDecoration(
                labelText: s.t('Name'), counterText: ''),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _clubId,
            decoration: InputDecoration(labelText: s.t('Batch')),
            dropdownColor: Uni.surface2,
            items: [
              for (final c in widget.clubs)
                DropdownMenuItem(
                    value: c.id,
                    child: Text(
                        'B${RegExp(r'\d+').firstMatch(c.name)?.group(0) ?? c.name}')),
            ],
            onChanged: (v) => setState(() => _clubId = v ?? _clubId),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _position,
            decoration: InputDecoration(labelText: s.t('Position')),
            dropdownColor: Uni.surface2,
            items: const [
              DropdownMenuItem(value: 'GK', child: Text('GK')),
              DropdownMenuItem(value: 'DEF', child: Text('DEF')),
              DropdownMenuItem(value: 'MID', child: Text('MID')),
              DropdownMenuItem(value: 'FWD', child: Text('FWD')),
            ],
            onChanged: (v) => setState(() => _position = v ?? _position),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _price,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            style: Uni.body(13),
            decoration: InputDecoration(
                labelText: s.t('Price (£m)'), hintText: s.t('e.g. 7.5')),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _status,
            decoration: InputDecoration(labelText: s.t('Injury status')),
            dropdownColor: Uni.surface2,
            items: [
              for (final st in uniAvailabilityStatuses)
                DropdownMenuItem(
                    value: st, child: Text(uniStatusLabel(s, st))),
            ],
            onChanged: (v) => setState(() => _status = v ?? _status),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            maxLines: 2,
            maxLength: 200,
            style: Uni.body(13),
            decoration: InputDecoration(
              labelText: s.t('Reason (optional)'),
              hintText: s.t('e.g. Hamstring injury'),
              counterText: '',
            ),
          ),
          if (_status != 'available') ...[
            const SizedBox(height: 8),
            TextField(
              controller: _returnGw,
              keyboardType: TextInputType.number,
              style: Uni.body(13),
              decoration: InputDecoration(
                labelText: s.t('Return gameweek (optional)'),
                hintText: s.t('e.g. 5'),
              ),
            ),
          ],
          const SizedBox(height: 8),
          TextField(
            controller: _news,
            maxLines: 2,
            maxLength: 200,
            style: Uni.body(13),
            decoration: InputDecoration(
              labelText: s.t('News (optional)'),
              hintText: s.t('e.g. Hamstring — 75% chance of playing'),
              counterText: '',
            ),
          ),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _active,
            onChanged: (v) => setState(() => _active = v),
            activeTrackColor: Uni.accent.withValues(alpha: 0.35),
            activeThumbColor: Uni.accent,
            title: Text(s.t('Selectable'), style: Uni.body(12.5)),
          ),
          if (_error != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(_error!, style: Uni.body(10.5, color: Uni.warn)),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(s.t('Cancel')),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: _saving
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Uni.onAccent),
                )
              : Text(widget.player == null ? s.t('Add') : s.t('Save')),
        ),
      ],
    );
  }
}