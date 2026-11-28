import 'package:fantasy_kl/features/pitch/deadline_banner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('arWeekday', () {
    test('maps every weekday', () {
      // 2026-11-30 is a Monday.
      const names = [
        'الاثنين',
        'الثلاثاء',
        'الأربعاء',
        'الخميس',
        'الجمعة',
        'السبت',
        'الأحد',
      ];
      for (var i = 0; i < 7; i++) {
        final d = DateTime(2026, 11, 30).add(Duration(days: i));
        expect(arWeekday(d), names[i], reason: 'weekday ${d.weekday}');
      }
    });
  });

  group('arClock', () {
    test('formats morning times with ص', () {
      expect(arClock(DateTime(2026, 1, 1, 9, 5)), '9:05 ص');
      expect(arClock(DateTime(2026, 1, 1, 0, 30)), '12:30 ص');
    });

    test('formats afternoon/evening times with م', () {
      expect(arClock(DateTime(2026, 1, 1, 16, 0)), '4:00 م');
      expect(arClock(DateTime(2026, 1, 1, 12, 0)), '12:00 م');
      expect(arClock(DateTime(2026, 1, 1, 23, 59)), '11:59 م');
    });
  });
}