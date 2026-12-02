import 'package:akarapps/features/solat/models/prayer_day.dart';
import 'package:akarapps/features/solat/services/prayer_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

PrayerDay day(int m, int d) => PrayerDay.fromJson({
  'date':
      '2026-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}',
  'hijri': '1448-06-19',
  'imsak': '05:42',
  'fajr': '05:52',
  'syuruk': '07:01',
  'dhuhr': '13:04',
  'asr': '16:27',
  'maghrib': '19:02',
  'isha': '20:16',
});

void main() {
  final days = [
    for (var d = 28; d <= 30; d++) day(11, d),
    for (var d = 1; d <= 10; d++) day(12, d),
  ];

  test('5 minutes before each prayer, only future ones', () {
    final r = PrayerNotifications.plan(days, DateTime(2026, 11, 30, 16, 0));
    expect(r.first.prayerTime.hour, 16); // Asar
    expect(r.first.at, DateTime(2026, 11, 30, 16, 22));
    expect(r.first.prayerTime, DateTime(2026, 11, 30, 16, 27));
  });

  test('reminder time already passed but prayer not yet: skipped', () {
    final r = PrayerNotifications.plan(days, DateTime(2026, 11, 30, 16, 24));
    expect(r.first.prayerTime, DateTime(2026, 11, 30, 19, 2)); // Maghrib
  });

  test('at most 7 days ahead, across month end', () {
    final r = PrayerNotifications.plan(days, DateTime(2026, 11, 30, 21, 0));
    expect(r.length, 7 * 5);
    expect(r.last.at, DateTime(2026, 12, 7, 20, 11));
  });

  test('ids are unique and fit in 32 bits', () {
    final r = PrayerNotifications.plan(days, DateTime(2026, 11, 28));
    expect(r.map((x) => x.id).toSet().length, r.length);
    expect(r.every((x) => x.id < 2147483647), isTrue);
    expect(r.first.id, 202611280); // 28 Nov 2026, Subuh
  });

  test('Malaysia time zone loads (it once failed on the phone)', () {
    PrayerNotifications.setupTimeZone();
    expect(tz.local.name, 'Asia/Kuala_Lumpur');
    expect(
      tz.TZDateTime.now(tz.local).timeZoneOffset,
      const Duration(hours: 8),
    );
  });
}
