import 'package:fantasy_kl/core/app_update.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('versionParts', () {
    test('parses plain and prefixed versions', () {
      expect(versionParts('1.0.1'), [1, 0, 1]);
      expect(versionParts('v1.2.3'), [1, 2, 3]);
      expect(versionParts('1.0'), [1, 0, 0]);
      expect(versionParts('2'), [2, 0, 0]);
    });

    test('ignores build metadata and pre-release suffixes', () {
      expect(versionParts('1.0.1+2'), [1, 0, 1]);
      expect(versionParts('v1.0.1-beta.2'), [1, 0, 1]);
      expect(versionParts('1.2.3-rc1'), [1, 2, 3]);
    });

    test('tolerates junk without throwing', () {
      expect(versionParts(''), [0, 0, 0]);
      expect(versionParts('abc'), [0, 0, 0]);
    });
  });

  group('compareVersions / isNewerVersion', () {
    test('detects newer, equal and older', () {
      expect(compareVersions('1.0.1', '1.0.0'), greaterThan(0));
      expect(compareVersions('1.1.0', '1.0.9'), greaterThan(0));
      expect(compareVersions('2.0.0', '1.99.99'), greaterThan(0));
      expect(compareVersions('1.0.1', '1.0.1'), 0);
      expect(compareVersions('1.0.0', '1.0.1'), lessThan(0));
      expect(compareVersions('v1.0.1', '1.0.0'), greaterThan(0));
      expect(compareVersions('1.0.1+2', '1.0.1+1'), 0);
    });

    test('numeric, not lexicographic', () {
      expect(isNewerVersion('10.0.0', '9.9.9'), isTrue);
      expect(isNewerVersion('1.10.0', '1.9.0'), isTrue);
    });

    test('isNewerVersion never treats the same version as new', () {
      expect(isNewerVersion('1.0.1', '1.0.1'), isFalse);
      expect(isNewerVersion('1.0.0', '1.0.1'), isFalse);
    });
  });

  group('AppRelease.fromJson', () {
    test('parses the GitHub releases shape', () {
      final r = AppRelease.fromJson({
        'tag_name': 'v1.0.1',
        'html_url': 'https://github.com/o/r/releases/tag/v1.0.1',
        'body': 'notes',
        'published_at': '2026-11-28T21:00:00Z',
      });
      expect(r, isNotNull);
      expect(r!.version, '1.0.1');
      expect(r.tag, 'v1.0.1');
      expect(r.url, contains('/releases/tag/v1.0.1'));
      expect(r.notes, 'notes');
      expect(r.publishedAt?.toUtc(), DateTime.utc(2026, 11, 28, 21));
    });

    test('parses the proxy shape', () {
      final r = AppRelease.fromJson({
        'version': '1.2.0',
        'tag': 'v1.2.0',
        'url': 'https://example.test/release',
        'notes': 'body',
      });
      expect(r!.version, '1.2.0');
      expect(r.tag, 'v1.2.0');
    });

    test('derives the version from the tag when version is missing', () {
      final r = AppRelease.fromJson({'tag': 'v3.4.5'});
      expect(r!.version, '3.4.5');
    });

    test('returns null when no release data exists', () {
      expect(AppRelease.fromJson({}), isNull);
      expect(AppRelease.fromJson({'version': ''}), isNull);
    });
  });
}