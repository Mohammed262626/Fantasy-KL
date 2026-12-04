// Update checks against GitHub releases.
//
// The app asks its Supabase `latest-release` function first (which proxies
// GitHub with a server-side token, so a private repo works), then falls back
// to the public GitHub API. Failures are silent — an update check must never
// block the app.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// `--dart-define=GITHUB_REPO=owner/repo`
const kGithubRepo = String.fromEnvironment(
  'GITHUB_REPO',
  defaultValue: 'Mohammed262626/Fantasy-KL',
);

const kUpdateCacheTtl = Duration(minutes: 20);

/// A release as published on GitHub (or returned by the proxy function).
/// One downloadable file attached to a release.
class ReleaseAsset {
  const ReleaseAsset({required this.name, required this.url, this.size = 0});

  final String name;
  final String url;
  final int size; // bytes (0 = unknown)

  bool get isApk => name.toLowerCase().endsWith('.apk');
}

class AppRelease {
  final String version; // 1.0.1 (no leading v)
  final String tag; // v1.0.1
  final String url; // release page
  final String notes;
  final DateTime? publishedAt;
  final List<ReleaseAsset> assets;

  const AppRelease({
    required this.version,
    required this.tag,
    required this.url,
    required this.notes,
    this.publishedAt,
    this.assets = const <ReleaseAsset>[],
  });

  /// The APK this device can install: arm64 build first, then any apk.
  ReleaseAsset? get apkAsset {
    ReleaseAsset? fallback;
    for (final a in assets) {
      if (!a.isApk || a.url.isEmpty) continue;
      if (a.name.contains('arm64')) return a;
      fallback ??= a;
    }
    return fallback;
  }

  /// Accepts both GitHub's shape (tag_name/html_url/body) and the proxy's
  /// normalised shape (tag/url/notes). Returns null when no usable tag exists.
  static AppRelease? fromJson(Map<String, dynamic> j) {
    final tag = (j['tag'] ?? j['tag_name'] ?? '').toString();
    var version = (j['version'] ?? '').toString();
    if (version.isEmpty) version = tag.replaceFirst(RegExp(r'^[vV]'), '');
    if (version.isEmpty) return null;

    final published = (j['published_at'] ?? j['publishedAt']) as String?;
    final assets = <ReleaseAsset>[];
    final rawAssets = j['assets'];
    if (rawAssets is List) {
      for (final raw in rawAssets) {
        if (raw is! Map) continue;
        final name = (raw['name'] ?? '').toString();
        final url = (raw['browser_download_url'] ?? raw['url'] ?? '').toString();
        final size = (raw['size'] is num) ? (raw['size'] as num).toInt() : 0;
        if (name.isNotEmpty && url.isNotEmpty) {
          assets.add(ReleaseAsset(name: name, url: url, size: size));
        }
      }
    }

    return AppRelease(
      version: version,
      tag: tag.isEmpty ? 'v$version' : tag,
      url: (j['url'] ?? j['html_url'] ?? '').toString(),
      notes: (j['notes'] ?? j['body'] ?? '').toString(),
      publishedAt: published == null ? null : DateTime.tryParse(published),
      assets: assets,
    );
  }

  Map<String, dynamic> toJson() => {
        'assets': [
          for (final a in assets)
            {'name': a.name, 'url': a.url, 'size': a.size},
        ],
        'version': version,
        'tag': tag,
        'url': url,
        'notes': notes,
        'published_at': publishedAt?.toUtc().toIso8601String(),
      };
}

/// `1.0.1` → `[1, 0, 1]`; ignores `v`, build metadata and pre-release suffixes.
List<int> versionParts(String version) {
  final core = version.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first;
  final chunks = core.split(RegExp(r'[.\-]'));
  return List.generate(3, (i) {
    if (i >= chunks.length) return 0;
    final digits = RegExp(r'^\d+').stringMatch(chunks[i]);
    return digits == null ? 0 : int.parse(digits);
  });
}

/// >0 when [a] is newer than [b], 0 when equal, <0 when older.
int compareVersions(String a, String b) {
  final pa = versionParts(a);
  final pb = versionParts(b);
  for (var i = 0; i < 3; i++) {
    final d = pa[i] - pb[i];
    if (d != 0) return d;
  }
  return 0;
}

bool isNewerVersion(String candidate, String current) =>
    compareVersions(candidate, current) > 0;

class UpdateChecker {
  UpdateChecker({this.repo = kGithubRepo, this.ttl = kUpdateCacheTtl});

  final String repo;
  final Duration ttl;

  static const _cachedJsonKey = 'update_latest_json';
  static const _checkedAtKey = 'update_checked_at';
  static const _dismissedKey = 'update_dismissed_version';

  static String get dismissedVersionKey => _dismissedKey;

  Future<AppRelease?> latest({bool force = false}) async {
    final prefs = await SharedPreferences.getInstance();

    if (!force) {
      final cached = _readCache(prefs);
      if (cached != null) return cached;
    }

    final release = await _fromProxy() ?? await _fromGithub();
    if (release == null) {
      // Network failed: a stale cached release still beats no banner at all.
      return _readCache(prefs, ignoreTtl: true);
    }

    await prefs.setString(_cachedJsonKey, jsonEncode(release.toJson()));
    await prefs.setInt(_checkedAtKey, DateTime.now().millisecondsSinceEpoch);
    return release;
  }

  AppRelease? _readCache(SharedPreferences prefs, {bool ignoreTtl = false}) {
    final raw = prefs.getString(_cachedJsonKey);
    if (raw == null) return null;
    if (!ignoreTtl) {
      final at = prefs.getInt(_checkedAtKey);
      if (at == null || DateTime.now().millisecondsSinceEpoch - at > ttl.inMilliseconds) {
        return null;
      }
    }
    try {
      return AppRelease.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// Supabase edge function, deployed with `GITHUB_TOKEN` (private repo safe).
  Future<AppRelease?> _fromProxy() async {
    try {
      final res = await Supabase.instance.client.functions
          .invoke('latest-release');
      final data = res.data;
      if (res.status != 200 || data is! Map) return null;
      return AppRelease.fromJson(Map<String, dynamic>.from(data));
    } catch (_) {
      return null;
    }
  }

  /// Public GitHub API fallback (works when the repo/releases are public).
  Future<AppRelease?> _fromGithub() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final req = await client.getUrl(
        Uri.parse('https://api.github.com/repos/$repo/releases/latest'),
      );
      req.headers
        ..set('Accept', 'application/vnd.github+json')
        ..set('User-Agent', 'kamsa-fantasy-app');
      final res = await req.close();
      if (res.statusCode != 200) return null;
      final body = await res.transform(utf8.decoder).join();
      return AppRelease.fromJson(jsonDecode(body) as Map<String, dynamic>);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

final appReleaseProvider = FutureProvider<AppRelease?>(
  (ref) => UpdateChecker().latest(),
);

/// Non-null only when a release newer than the installed build exists and the
/// manager has not dismissed that version yet.
final pendingUpdateProvider = FutureProvider<AppRelease?>((ref) async {
  final release = await ref.watch(appReleaseProvider.future);
  if (release == null || release.version.isEmpty) return null;

  final info = await PackageInfo.fromPlatform();
  if (!isNewerVersion(release.version, info.version)) return null;

  final prefs = await SharedPreferences.getInstance();
  if (prefs.getString(UpdateChecker.dismissedVersionKey) == release.version) {
    return null;
  }
  return release;
});