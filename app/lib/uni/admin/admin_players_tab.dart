import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';

class AdminPlayersTab extends ConsumerStatefulWidget {
  const AdminPlayersTab({super.key});

  @override
  ConsumerState<AdminPlayersTab> createState() => _AdminPlayersTabState();
}

class _AdminPlayersTabState extends ConsumerState<AdminPlayersTab> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final players = ref.watch(uniPlayersProvider).value ?? const <UniPlayer>[];
    final clubs = ref.watch(uniClubsProvider).value ?? const <UniClub>[];
    final q = _query.trim().toLowerCase();
    final list = players.where((p) {
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          (p.club?.name.toLowerCase().contains(q) ?? false);
    }).toList()
      ..sort((a, b) =>
          (a.club?.name ?? '').compareTo(b.club?.name ?? '') != 0
              ? (a.club?.name ?? '').compareTo(b.club?.name ?? '')
              : a.name.compareTo(b.name));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _query = v),
                  style: Uni.body(12.5),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Search players…',
                    prefixIcon: Icon(Icons.search, size: 18),
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: clubs.isEmpty ? null : () => _edit(clubs, null),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add'),
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Text('${list.length} players', style: Uni.num(9, color: Uni.faint)),
              const Spacer(),
              Text('Price range 2.0 – 15.0',
                  style: Uni.body(9, color: Uni.faint)),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (context, i) {
              final p = list[i];
              return Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                decoration: Uni.card(
                  color: p.isActive ? Uni.surface : Uni.surface.withValues(alpha: 0.6),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: (p.club?.color ?? Uni.green).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                            color: (p.club?.color ?? Uni.green)
                                .withValues(alpha: 0.5)),
                      ),
                      child: Text(p.position,
                          style: Uni.num(8, color: Uni.text)),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(p.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Uni.title(12)),
                              ),
                              if (!p.isActive) ...[
                                const SizedBox(width: 5),
                                Text('OFF',
                                    style: Uni.num(7, color: Uni.red)),
                              ],
                            ],
                          ),
                          Text(
                            '${p.club?.name ?? '—'} · £${p.price.toStringAsFixed(1)}m',
                            style: Uni.body(9.5, color: Uni.dim),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Edit player',
                      onPressed: () => _edit(clubs, p),
                      icon: const Icon(Icons.edit_outlined,
                          size: 18, color: Uni.dim),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _edit(List<UniClub> clubs, UniPlayer? player) async {
    final result = await showDialog<Map<String, dynamic>>(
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
      _snack(player == null ? 'Player added.' : 'Player updated.');
    } on PostgrestException catch (e) {
      _snack(e.message.contains('price')
          ? 'Price must be between 2.0 and 15.0.'
          : 'Could not save the player.');
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 3)),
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
  late String _position;
  late String _clubId;
  late bool _active;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = widget.player;
    _name = TextEditingController(text: p?.name ?? '');
    _price = TextEditingController(
        text: (p?.price ?? 5.0).toStringAsFixed(1));
    _position = p?.position ?? 'MID';
    _clubId = p?.clubId ?? widget.clubs.first.id;
    _active = p?.isActive ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Uni.surface,
      title: Text(widget.player == null ? 'Add player' : 'Edit player',
          style: Uni.title(17)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              maxLength: 40,
              style: Uni.body(13),
              decoration: const InputDecoration(
                  labelText: 'Name', counterText: ''),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _clubId,
              decoration: const InputDecoration(labelText: 'Club'),
              dropdownColor: Uni.surface2,
              items: [
                for (final c in widget.clubs)
                  DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: (v) => setState(() => _clubId = v ?? _clubId),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _position,
              decoration: const InputDecoration(labelText: 'Position'),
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
              decoration: const InputDecoration(
                  labelText: 'Price (£m)', hintText: 'e.g. 7.5'),
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _active,
              onChanged: (v) => setState(() => _active = v),
              activeTrackColor: Uni.lime.withValues(alpha: 0.35),
              activeThumbColor: Uni.lime,
              title: Text('Selectable', style: Uni.body(12.5)),
            ),
            if (_error != null)
              Text(_error!, style: Uni.body(10.5, color: Uni.red)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final name = _name.text.trim();
            final price = double.tryParse(_price.text.trim());
            if (name.length < 2) {
              setState(() => _error = 'Name is too short.');
              return;
            }
            if (price == null || price < 2.0 || price > 15.0) {
              setState(() => _error = 'Price must be between 2.0 and 15.0.');
              return;
            }
            Navigator.of(context).pop({
              'name': name,
              'club_id': _clubId,
              'position': _position,
              'price': double.parse(price.toStringAsFixed(1)),
              'is_active': _active,
            });
          },
          child: Text(widget.player == null ? 'Add' : 'Save'),
        ),
      ],
    );
  }
}