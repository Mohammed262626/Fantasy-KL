import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/player_avatar.dart';
import '../../core/theme.dart';
import '../admin_providers.dart';
import '../admin_widgets.dart';

class PlayersPage extends ConsumerStatefulWidget {
  const PlayersPage({super.key});

  @override
  ConsumerState<PlayersPage> createState() => _PlayersPageState();
}

class _PlayersPageState extends ConsumerState<PlayersPage> {
  String? _clubFilter;
  String _search = '';

  static const _statuses = [
    ('available', 'متاح'),
    ('doubtful', 'مشكوك'),
    ('injured', 'مصاب'),
    ('suspended', 'موقوف'),
    ('unavailable', 'غير متاح'),
  ];

  static Color _statusColor(dynamic status) => switch (status) {
        'available' => K.emerald,
        'doubtful' => K.amber,
        'injured' => K.red,
        'suspended' => K.red,
        _ => K.textDim,
      };

  static String _statusLabel(dynamic status) {
    for (final (key, label) in _statuses) {
      if (key == status) return label;
    }
    return '';
  }

  Future<void> _playerDialog(List<Map<String, dynamic>> clubs,
      {Map<String, dynamic>? existing}) async {
    if (clubs.isEmpty) {
      adminSnack(context, 'لا توجد فرق بعد', error: true);
      return;
    }
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _PlayerDialog(existing: existing, clubs: clubs),
    );
    if (result == null) return;
    final client = Supabase.instance.client;
    try {
      if (existing == null) {
        await client.from('uni_players').insert(result);
      } else {
        await client
            .from('uni_players')
            .update(result)
            .eq('id', existing['id']);
      }
      ref.invalidate(adminPlayersProvider);
      if (!mounted) return;
      adminSnack(context, 'تم حفظ اللاعب');
    } on PostgrestException catch (e) {
      if (mounted) {
        adminSnack(
            context,
            e.message.contains('price')
                ? 'السعر يجب أن يكون بين 2.0 و 15.0'
                : 'تعذر الحفظ: ${e.message}',
            error: true);
      }
    }
  }

  /// Raise every active player's price by a chosen 5–20%. The server clamps at
  /// the 15.0m ceiling.
  Future<void> _priceChange() async {
    final percent = await showDialog<double>(
      context: context,
      builder: (_) => const _PriceChangeDialog(),
    );
    if (percent == null || !mounted) return;
    try {
      final count = await Supabase.instance.client
          .rpc('uni_admin_apply_price_change', params: {'p_percent': percent});
      ref.invalidate(adminPlayersProvider);
      if (!mounted) return;
      adminSnack(context, 'تم رفع الأسعار · $count لاعب');
    } on PostgrestException catch (e) {
      if (mounted) {
        adminSnack(
            context,
            e.message.contains('percent')
                ? 'اختر نسبة بين 5 و 20'
                : 'تعذر تحديث الأسعار',
            error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final clubsAsync = ref.watch(adminClubsProvider);
    final playersAsync = ref.watch(adminPlayersProvider);
    if (clubsAsync.isLoading && !clubsAsync.hasValue) {
      return Center(child: CircularProgressIndicator(color: K.cyan));
    }
    final clubs = clubsAsync.value ?? const <Map<String, dynamic>>[];
    final players = playersAsync.value ?? const <Map<String, dynamic>>[];
    final clubName = <String, String>{
      for (final c in clubs) c['id'] as String: (c['short_name'] ?? c['name'] ?? '') as String,
    };

    final filtered = players.where((p) {
      if (_clubFilter != null && p['club_id'] != _clubFilter) return false;
      if (_search.isNotEmpty) {
        final q = _search.toLowerCase();
        final name = (p['name'] ?? '').toString().toLowerCase();
        final club = (clubName[p['club_id']] ?? '').toLowerCase();
        if (!name.contains(q) && !club.contains(q)) return false;
      }
      return true;
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('اللاعبون والفرق',
                  style:
                      TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            OutlinedButton.icon(
              onPressed: players.isEmpty ? null : _priceChange,
              icon: const Icon(Icons.trending_up, size: 18),
              label: const Text('رفع الأسعار'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: () => _playerDialog(clubs),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('لاعب جديد'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AdminCard(
          title: 'الفرق (${clubs.length})',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in clubs)
                InputChip(
                  label: Text(
                      '${c['name']} (${c['short_name'] ?? ''})',
                      style: const TextStyle(fontSize: 11.5)),
                  onPressed: () => setState(() => _clubFilter = c['id'] as String),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            SizedBox(
              width: 220,
              child: DropdownButtonFormField<String?>(
                initialValue: _clubFilter,
                decoration: adminField('الفريق'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('كل الفرق')),
                  for (final c in clubs)
                    DropdownMenuItem(
                        value: c['id'] as String,
                        child: Text(c['name'] as String)),
                ],
                onChanged: (v) => setState(() => _clubFilter = v),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                decoration: adminField('بحث بالاسم'),
                onChanged: (v) => setState(() => _search = v.trim()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AdminCard(
          title: 'اللاعبون (${filtered.length})',
          child: Column(
            children: [
              for (final p in filtered)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 42,
                        child: Text((p['position'] ?? '').toString(),
                            style: TextStyle(
                                color: K.cyan,
                                fontSize: 11,
                                fontWeight: FontWeight.w800)),
                      ),
                      Expanded(
                        child: Text(
                          '${p['name']} · ${clubName[p['club_id']] ?? '؟'}'
                          '${p['is_active'] == false ? ' · موقوف عن السوق' : ''}',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                      Text('£${(p['price'] as num?)?.toStringAsFixed(1) ?? '—'}',
                          style: TextStyle(
                              color: K.primary, fontSize: 12)),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 80,
                        child: Text(
                            p['status'] == 'available'
                                ? 'متاح'
                                : _statusLabel(p['status']),
                            style: TextStyle(
                                color: _statusColor(p['status']),
                                fontSize: 10.5)),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            _playerDialog(clubs, existing: p),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PlayerDialog extends StatefulWidget {
  const _PlayerDialog({required this.clubs, this.existing});

  final List<Map<String, dynamic>> clubs;
  final Map<String, dynamic>? existing;

  @override
  State<_PlayerDialog> createState() => _PlayerDialogState();
}

class _PlayerDialogState extends State<_PlayerDialog> {
  final _form = GlobalKey<FormState>();
  late final _name =
      TextEditingController(text: widget.existing?['name']?.toString());
  late final _price = TextEditingController(
      text: (widget.existing?['price'] as num?)?.toStringAsFixed(1) ?? '6.0');
  late final _photo =
      TextEditingController(text: widget.existing?['photo_url']?.toString());
  late final _news =
      TextEditingController(text: widget.existing?['news']?.toString());
  late final _note =
      TextEditingController(text: widget.existing?['status_note']?.toString());
  late final _returnGw = TextEditingController(
      text: widget.existing?['return_gameweek']?.toString() ?? '');
  late String _club = (widget.existing?['club_id'] ?? widget.clubs.first['id'])
      .toString();
  late String _position =
      (widget.existing?['position'] ?? 'MID').toString();
  late String _status =
      (widget.existing?['status'] ?? 'available').toString();
  late bool _active = widget.existing?['is_active'] != false;

  static const _positions = ['GK', 'DEF', 'MID', 'FWD'];
  static const _statuses = [
    ('available', 'متاح'),
    ('doubtful', 'مشكوك'),
    ('injured', 'مصاب'),
    ('suspended', 'موقوف'),
    ('unavailable', 'غير متاح'),
  ];

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _photo.dispose();
    _news.dispose();
    _note.dispose();
    _returnGw.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, {
      'club_id': _club,
      'name': _name.text.trim(),
      'position': _position,
      'price': double.tryParse(_price.text.trim()) ?? 6.0,
      'is_active': _active,
      'status': _status,
      'photo_url': _photo.text.trim().isEmpty ? null : _photo.text.trim(),
      'news': _news.text.trim().isEmpty ? null : _news.text.trim(),
      'status_note': _note.text.trim().isEmpty ? null : _note.text.trim(),
      'return_gameweek':
          _status == 'available' ? null : int.tryParse(_returnGw.text.trim()),
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: K.surface,
      title: Text(widget.existing == null ? 'لاعب جديد' : 'تعديل اللاعب'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: adminField('اسم اللاعب'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                ),
                const SizedBox(height: 10),
                // losing this field would wipe photos on every edit
                TextFormField(
                  controller: _photo,
                  onChanged: (_) => setState(() {}),
                  decoration:
                      adminField('رابط الصورة (اتركه فارغاً للصورة الافتراضية)'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    PlayerAvatar(
                      name: _name.text.trim().isEmpty ? 'لاعب' : _name.text.trim(),
                      photoUrl: _photo.text.trim(),
                      batchShort: () {
                        for (final t in widget.clubs) {
                          if (t['id'] == _club) {
                            return t['short_name']?.toString();
                          }
                        }
                        return null;
                      }(),
                      size: 54,
                      showJersey: true,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _photo.text.trim().isEmpty
                            ? 'بدون رابط — ستظهر الصورة الافتراضية بلون الدفعة'
                            : 'معاينة الصورة (تُخزَّن مؤقتاً على الجهاز)',
                        style: TextStyle(fontSize: 11.5, color: K.textDim),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _club,
                        decoration: adminField('الدفعة'),
                        items: [
                          for (final t in widget.clubs)
                            DropdownMenuItem(
                                value: t['id'] as String,
                                child: Text(t['name'] as String)),
                        ],
                        onChanged: (v) => setState(() => _club = v!),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _position,
                        decoration: adminField('المركز'),
                        items: [
                          for (final p in _positions)
                            DropdownMenuItem(value: p, child: Text(p)),
                        ],
                        onChanged: (v) => setState(() => _position = v!),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _price,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: adminField('السعر (مليون)'),
                        validator: (v) {
                          final d = double.tryParse(v?.trim() ?? '');
                          if (d == null || d < 2 || d > 15) {
                            return 'من 2.0 إلى 15.0';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _status,
                        decoration: adminField('الحالة'),
                        items: [
                          for (final (key, label) in _statuses)
                            DropdownMenuItem(
                                value: key, child: Text(label)),
                        ],
                        onChanged: (v) => setState(() => _status = v!),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                          controller: _news, decoration: adminField('الخبر')),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                          controller: _note,
                          decoration: adminField('ملاحظة الحالة')),
                    ),
                  ],
                ),
                if (_status != 'available') ...[
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _returnGw,
                    keyboardType: TextInputType.number,
                    decoration: adminField('جولة العودة (اختياري)'),
                  ),
                ],
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                  activeTrackColor: K.cyan.withValues(alpha: 0.35),
                  title: const Text('متاح في السوق',
                      style: TextStyle(fontSize: 12.5)),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: _save, child: const Text('حفظ')),
      ],
    );
  }
}

class _PriceChangeDialog extends StatefulWidget {
  const _PriceChangeDialog();

  @override
  State<_PriceChangeDialog> createState() => _PriceChangeDialogState();
}

class _PriceChangeDialogState extends State<_PriceChangeDialog> {
  double _percent = 10;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: K.surface,
      title: const Text('رفع الأسعار'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${_percent.toStringAsFixed(0)}%',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: K.cyan)),
            Slider(
              value: _percent,
              min: 5,
              max: 20,
              divisions: 15,
              label: '${_percent.toStringAsFixed(0)}%',
              activeColor: K.cyan,
              onChanged: (v) => setState(() => _percent = v),
            ),
            Text('تُرفع أسعار كل اللاعبين النشطين بهذه النسبة، بحد أقصى 15.0م.',
                style: TextStyle(color: K.textDim, fontSize: 11.5)),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
            onPressed: () => Navigator.pop(context, _percent),
            child: const Text('متابعة')),
      ],
    );
  }
}
