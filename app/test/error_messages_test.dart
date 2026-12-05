import 'package:fantasy_kl/features/pitch/pitch_providers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('squadErrorAr', () {
    test('maps the squad rules', () {
      expect(squadErrorAr('squad_full'), 'تشكيلتك مكتملة (١٥ لاعباً)');
      expect(squadErrorAr('position_quota_reached'),
          'اكتمل عدد لاعبي هذا المركز (٢ حارس · ٥ دفاع · ٥ وسط · ٣ هجوم)');
      expect(squadErrorAr('max_4_per_batch'), '٤ لاعبين كحد أقصى من كل دفعة');
      expect(squadErrorAr('not_enough_budget'), 'الميزانية غير كافية');
      expect(squadErrorAr('player_already_in_squad'), 'اللاعب موجود بالفعل');
      expect(squadErrorAr('player_unavailable'), 'اللاعب غير متاح');
    });

    test('maps the lineup rules', () {
      expect(squadErrorAr('must start exactly 11 players'),
          'ابدأ بأحد عشر لاعباً بالضبط');
      expect(squadErrorAr('bench must be 4 players'),
          'مقاعد البدلاء أربعة لاعبين');
      expect(squadErrorAr('invalid starting formation'),
          'تشكيلة غير صالحة: حارس + ٣-٥ دفاع + ٢-٥ وسط + ١-٣ هجوم');
      expect(squadErrorAr('captain and vice must differ'),
          'الكابتن ونائبه يجب أن يختلفا');
      expect(squadErrorAr('captain_and_vice_must_be_starters'),
          'الكابتن والنائب من الأساسيين');
      expect(squadErrorAr('lineup locked for this gameweek'),
          'الجولة مقفلة — انتظر النشر');
      expect(squadErrorAr('chip already used this season'), 'الرقاقة مستخدمة من قبل');
    });

    test('maps the transfer rules', () {
      expect(squadErrorAr('position_mismatch'),
          'استبدل اللاعب ببديل في نفس المركز (حارس/دفاع/وسط/هجوم)');
      expect(squadErrorAr('player_out_not_in_squad'), 'اللاعب ليس ضمن فريقك');
      expect(squadErrorAr('deadline_passed'), 'انتهى وقت التعديل لهذه الجولة');
      expect(squadErrorAr('no_transfers'), 'لم تحدد أي انتقال');
      expect(squadErrorAr('invalid_transfer'), 'بيانات الانتقال غير صحيحة');
    });

    test('maps entry and window errors', () {
      expect(squadErrorAr('no_fantasy_entry'), 'لا يوجد فريق — أنشئ فريقك أولاً');
      expect(squadErrorAr('entry_already_exists'), 'لديك فريق بالفعل');
      expect(squadErrorAr('no_open_gameweek'),
          'لا توجد جولة مفتوحة للانتقالات الآن');
      expect(squadErrorAr('squad_incomplete'), 'أكمل فريقك (١٥ لاعباً) أولاً');
    });

    test('tolerates postgres exception prefixes and punctuation', () {
      expect(squadErrorAr('P0001: squad_full'), "تشكيلتك مكتملة (١٥ لاعباً)");
      expect(squadErrorAr('ERROR: not_enough_budget!'), 'الميزانية غير كافية');
    });

    test('falls back to a prefixed raw message', () {
      expect(squadErrorAr('boom'), 'خطأ: boom');
      expect(squadErrorAr('some_unknown_thing'), 'خطأ: some_unknown_thing');
    });
  });
}