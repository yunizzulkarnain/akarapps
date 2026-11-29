import 'package:akarapps/app/lang.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:akarapps/features/solat/logic/next_prayer.dart';
import 'package:akarapps/features/solat/models/prayer_day.dart';

PrayerDay day(int y, int m, int d) => PrayerDay.fromJson({
  'date': '$y-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}',
  'hijri': '1448-05-21',
  'imsak': '05:38',
  'fajr': '05:48',
  'syuruk': '06:55',
  'dhuhr': '13:00',
  'asr': '16:20',
  'maghrib': '18:58',
  'isha': '20:09',
});

void main() {
  final days = [day(2026, 11, 29), day(2026, 11, 30), day(2026, 12, 1)];

  test('picks the next prayer in the same day', () {
    final n = findNextPrayer(days, DateTime(2026, 11, 29, 14, 0))!;
    expect(n.name, 'Asr');
    expect(n.time, DateTime(2026, 11, 29, 16, 20));
  });

  test('at the exact prayer time, moves on to the next one', () {
    expect(findNextPrayer(days, DateTime(2026, 11, 29, 13, 0))!.name, 'Asr');
  });

  test('after Isyak, next is tomorrow Subuh', () {
    final n = findNextPrayer(days, DateTime(2026, 11, 29, 21, 0))!;
    expect(n.name, 'Fajr');
    expect(n.time, DateTime(2026, 11, 30, 5, 48));
  });

  test('after Isyak on the last day of the month, uses next month', () {
    final n = findNextPrayer(days, DateTime(2026, 11, 30, 23, 59))!;
    expect(n.time, DateTime(2026, 12, 1, 5, 48));
  });

  test('null when nothing is left', () {
    expect(findNextPrayer(days, DateTime(2026, 12, 1, 21, 0)), isNull);
  });

  test('findToday', () {
    expect(
      findToday(days, DateTime(2026, 11, 30, 10))!.date,
      DateTime(2026, 11, 30),
    );
    expect(findToday(days, DateTime(2026, 12, 5)), isNull);
  });

  test('text helpers (English, the default)', () {
    expect(countdownText(const Duration(minutes: 135)), '2 h 15 min');
    expect(countdownText(const Duration(minutes: 45)), '45 min');
    expect(countdownText(const Duration(minutes: 60)), '1 h');
    expect(countdownText(const Duration(seconds: 30)), 'under 1 min');
    expect(longDate(DateTime(2026, 11, 28)), 'Saturday, 28 November 2026');
    expect(hijriText('1448-05-21'), '21 Jumada al-Awwal 1448');
    expect(hhmm(DateTime(2026, 1, 1, 5, 7)), '05:07');
  });

  test('text helpers in Malay', () {
    Lang.current.value = AppLang.ms;
    addTearDown(() => Lang.current.value = AppLang.en);
    expect(countdownText(const Duration(minutes: 135)), '2 jam 15 min');
    expect(countdownText(const Duration(seconds: 30)), 'kurang 1 min');
    expect(longDate(DateTime(2026, 11, 28)), 'Sabtu, 28 November 2026');
    expect(hijriText('1448-05-21'), '21 Jamadilawal 1448');
    expect(findNextPrayer(days, DateTime(2026, 11, 29, 14, 0))!.name, 'Asar');
  });
}
