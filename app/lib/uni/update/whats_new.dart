// Server-driven "what's new" notes, shown once per installed version.
//
// The text lives in public.uni_release_notes and is read with the
// uni_whats_new(version, language) RPC. Wording is kept short and friendly
// for a normal manager. Failures are silent so app startup is never blocked.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/app_strings.dart';
import '../theme.dart';

class UniReleaseNotes {
  const UniReleaseNotes({
    required this.version,
    required this.title,
    required this.items,
  });

  final String version;
  final String title;
  final List<String> items;

  factory UniReleaseNotes.fromJson(Map<String, dynamic> j) {
    final rawItems = j['items'];
    return UniReleaseNotes(
      version: (j['version'] ?? '').toString(),
      title: (j['title'] ?? '').toString(),
      items: (rawItems is List ? rawItems : const [])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(),
    );
  }
}

/// Ask the server for the installed version's notes in [lang]. Returns null
/// when that version has no notes or the network fails.
Future<UniReleaseNotes?> fetchUniWhatsNew(String version, String lang) async {
  try {
    final raw = await Supabase.instance.client.rpc(
      'uni_whats_new',
      params: {'p_version': version, 'p_lang': lang},
    );
    if (raw == null) return null;
    Map<String, dynamic>? map;
    if (raw is Map) {
      map = raw.cast<String, dynamic>();
    } else if (raw is String && raw.trim().isNotEmpty) {
      final decoded = jsonDecode(raw);
      if (decoded is Map) map = decoded.cast<String, dynamic>();
    }
    if (map == null) return null;
    final notes = UniReleaseNotes.fromJson(map);
    return notes.items.isEmpty ? null : notes;
  } catch (_) {
    return null;
  }
}

String _seenKey(String version) => 'uni_whats_new_seen_$version';

/// Shows the what's-new sheet once for the installed app version.
/// Called after the shell's first frame (i.e. signed in and past the squad
/// gate), so it never interrupts login, password reset or squad building.
Future<void> maybeShowUniWhatsNew(BuildContext context, WidgetRef ref) async {
  try {
    final info = await PackageInfo.fromPlatform();
    final version = info.version.trim();
    if (version.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_seenKey(version)) ?? false) return;
    if (!context.mounted) return;
    final lang = AppStrings.of(context).isArabic ? 'ar' : 'en';
    final notes = await fetchUniWhatsNew(version, lang);
    if (notes == null || !context.mounted) return;
    await prefs.setBool(_seenKey(version), true);
    if (!context.mounted) return;
    await showUniWhatsNewSheet(context, notes);
  } catch (_) {
    // A note must never interrupt the app.
  }
}

Future<void> showUniWhatsNewSheet(BuildContext context, UniReleaseNotes notes) {
  final s = AppStrings.of(context);
  final title = notes.title.trim().isEmpty ? s.t("What's new") : notes.title;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Uni.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          10,
          18,
          18 + MediaQuery.viewInsetsOf(sheetCtx).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Uni.line,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Uni.accent.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    size: 21,
                    color: Uni.accent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: Uni.title(16)),
                      if (notes.version.isNotEmpty)
                        Text(
                          'v${notes.version}',
                          style: Uni.num(9.5, color: Uni.faint),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final item in notes.items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Icon(
                                Icons.check_circle_rounded,
                                size: 17,
                                color: Uni.accent,
                              ),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                item,
                                style: Uni.body(
                                  12.5,
                                  color: Uni.text,
                                  weight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => Navigator.of(sheetCtx).pop(),
              child: Text(s.t('Got it')),
            ),
          ],
        ),
      ),
    ),
  );
}
