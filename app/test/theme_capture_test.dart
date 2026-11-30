import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Regression guard for the dark-mode bug where a screen stayed light:
/// a top-level `final _x = K.something;` is initialised once and never
/// recomputed, so every widget using it kept the day colour forever.
///
/// Palette colours must be read in `build` (getter, field access, or a `K.*` /
/// `P.*` expression), never captured in a top-level final.
void main() {
  test('no top-level final captures palette colours', () {
    final offenders = <String>[];
    final pattern = RegExp(r'^final\s+_[A-Za-z0-9]+\s*=\s*[KP]\.[A-Za-z0-9]+;');

    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));

    for (final file in files) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (pattern.hasMatch(lines[i])) {
          offenders.add('${file.path}:${i + 1}  ${lines[i].trim()}');
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason: 'Use getters instead — e.g. `Color get _rowA => K.canvas;` — so the '
          'value follows the active theme:\n${offenders.join('\n')}',
    );
  });
}