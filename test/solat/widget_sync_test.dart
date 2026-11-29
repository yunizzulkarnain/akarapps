import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:akarapps/features/solat/models/prayer_day.dart';
import 'package:akarapps/features/solat/services/widget_sync.dart';

PrayerDay day(int d) => PrayerDay.fromJson({
  'date': '2026-11-${d.toString().padLeft(2, '0')}',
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
  test('widget JSON has only today onward, with the fields Kotlin reads', () {
    final j = jsonDecode(
      WidgetSync.buildJson('SGR01', [
        day(27),
        day(28),
        day(29),
      ], DateTime(2026, 11, 28, 10)),
    );
    expect(j['zone'], 'SGR01');
    expect(j['place'], 'SGR01'); // no town name -> zone code
    final days = j['days'] as List;
    expect(days.map((d) => d['date']), ['2026-11-28', '2026-11-29']);
    for (final k in [
      'date',
      'hijriText',
      'fajr',
      'dhuhr',
      'asr',
      'maghrib',
      'isha',
    ]) {
      expect(days.first[k], isA<String>(), reason: k);
    }
    expect(days.first['hijriText'], '21 Jumada al-Awwal 1448');
    expect(j['names'], ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha']);
    expect(days.first['asr'], '16:20');
    expect(days.first['dateText'], 'Saturday, 28 November 2026');
  });

  test('widget JSON carries the town name', () {
    final j = jsonDecode(
      WidgetSync.buildJson(
        'SGR01',
        [day(28)],
        DateTime(2026, 11, 28),
        place: 'Kajang',
      ),
    );
    expect(j['place'], 'Kajang');
  });
}
