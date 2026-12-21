import 'package:flutter_test/flutter_test.dart';
import 'package:noxo/assistant/reminders.dart';
import 'package:noxo/life/tasks.dart';

void main() {
  final now = DateTime(2026, 11, 25, 14);

  test('understands the dates the AI or the user give', () {
    expect(parseFrenchWhen('demain 9h', now), DateTime(2026, 11, 26, 9));
    expect(parseFrenchWhen('16:30', now), DateTime(2026, 11, 25, 16, 30));
    expect(parseFrenchWhen('10h', now), DateTime(2026, 11, 26, 10));
    expect(parseFrenchWhen('3/12 à 8h15', now), DateTime(2026, 12, 3, 8, 15));
    expect(parseFrenchWhen('dans 20 min', now), DateTime(2026, 11, 25, 14, 20));
    expect(parseFrenchWhen('plus tard', now), isNull);
    expect(parseWhen('2026-11-26 10:00'), DateTime(2026, 11, 26, 10));
  });

  test('repetition words of the AI', () {
    final due = DateTime(2026, 11, 26, 10); // a Thursday
    expect(repeatFromWord('jour', due), const Recurrence.daily());
    expect(repeatFromWord('semaine', due), Recurrence.weekly([4]));
    expect(repeatFromWord('mois', due), const Recurrence.monthly(26));
    expect(repeatFromWord('aucune', due).repeats, isFalse);
  });

  test('phones first among notification services', () {
    expect(
      parseNotifyServices([
        {
          'domain': 'notify',
          'services': {'send_message': {}, 'zz': {}, 'mobile_app_pixel': {}},
        },
      ]),
      ['notify.mobile_app_pixel', 'notify.zz'],
    );
  });
}
