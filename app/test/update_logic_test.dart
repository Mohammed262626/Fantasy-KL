import 'package:fantasy_kl/core/app_update.dart';
import 'package:fantasy_kl/core/update_downloader.dart';
import 'package:flutter_test/flutter_test.dart';

/// The updater must pick the right file and never claim success for a state it
/// is not in. (The download itself is exercised on device.)
void main() {
  Map<String, dynamic> releaseJson({List<Map<String, dynamic>>? assets}) => {
        'tag_name': 'v1.7.0',
        'html_url': 'https://github.com/x/y/releases/tag/v1.7.0',
        'body': 'notes',
        'published_at': '2026-12-04T10:00:00Z',
        'assets': assets ??
            [
              {
                'name': 'app-arm64-v8a-release.apk',
                'browser_download_url': 'https://example/apk',
                'size': 27621347,
              },
              {
                'name': 'app-arm64-v8a-release.apk.sha256',
                'browser_download_url': 'https://example/sha',
                'size': 64,
              },
            ],
      };

  test('fromJson keeps the assets and finds the arm64 APK', () {
    final r = AppRelease.fromJson(releaseJson())!;
    expect(r.version, '1.7.0');
    expect(r.assets.length, 2);
    expect(r.apkAsset, isNotNull);
    expect(r.apkAsset!.name, 'app-arm64-v8a-release.apk');
    expect(r.apkAsset!.size, 27621347);
  });

  test('apkAsset falls back to any apk when arm64 is absent', () {
    final r = AppRelease.fromJson(releaseJson(assets: [
      {'name': 'notes.txt', 'browser_download_url': 'https://example/t', 'size': 1},
      {'name': 'app-release.apk', 'browser_download_url': 'https://example/a', 'size': 2},
    ]))!;
    expect(r.apkAsset!.name, 'app-release.apk');
  });

  test('no apk asset at all -> null (screen offers GitHub instead)', () {
    final r = AppRelease.fromJson(releaseJson(assets: [
      {'name': 'changelog.md', 'browser_download_url': 'https://example/c', 'size': 1},
    ]))!;
    expect(r.apkAsset, isNull);
  });

  test('assets survive the local cache round-trip', () {
    final r = AppRelease.fromJson(releaseJson())!;
    final again = AppRelease.fromJson(r.toJson())!;
    expect(again.version, r.version);
    expect(again.apkAsset!.url, r.apkAsset!.url);
    expect(again.apkAsset!.size, r.apkAsset!.size);
  });

  test('progress is clamped and safe with an unknown total', () {
    const unknown = UpdateState(phase: UpdatePhase.downloading, received: 10);
    expect(unknown.progress, 0);
    const half = UpdateState(phase: UpdatePhase.downloading, received: 50, total: 100);
    expect(half.progress, 0.5);
    expect(half.busy, isTrue);
    expect(const UpdateState().busy, isFalse);
  });

  test('only a newer version counts as an update', () {
    expect(isNewerVersion('1.7.0', '1.6.5'), isTrue);
    expect(isNewerVersion('1.6.5', '1.7.0'), isFalse);
    expect(isNewerVersion('1.6.5', '1.6.5'), isFalse);
  });
}