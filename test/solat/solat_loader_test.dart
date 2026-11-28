import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:akarapps/features/solat/services/solat_loader.dart';
import 'package:akarapps/features/solat/services/solat_repository.dart';
import 'package:akarapps/features/solat/services/solat_service.dart';

/// Fake e-Solat: answers with the right number of days for the month asked.
/// Months in [missing] fail (e.g. "not published yet").
SolatRepository fakeRepo(List<String> asked, {Set<int> missing = const {}}) =>
    SolatRepository(
      service: SolatService(
        client: MockClient((req) async {
          if (!req.url.host.contains('e-solat')) {
            return http.Response('down', 500);
          }
          final end = Uri.splitQueryString(req.body)['dateend']!; // yyyy-MM-dd
          final month = int.parse(end.substring(5, 7));
          asked.add(end.substring(0, 7));
          if (missing.contains(month)) {
            return http.Response('{"prayerTime":[]}', 200);
          }
          final last = int.parse(end.substring(8));
          return http.Response(
            jsonEncode({
              'prayerTime': [
                for (var d = 1; d <= last; d++)
                  {
                    'hijri': '1448-05-21',
                    'date': '$d-x-2026',
                    'imsak': '05:38:00',
                    'fajr': '05:48:00',
                    'syuruk': '06:55:00',
                    'dhuhr': '13:00:00',
                    'asr': '16:20:00',
                    'maghrib': '18:58:00',
                    'isha': '20:09:00',
                  },
              ],
            }),
            200,
          );
        }),
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('mid-month: only this month', () async {
    final asked = <String>[];
    final r = await loadDays(fakeRepo(asked), 'SGR01', DateTime(2026, 11, 10));
    expect(asked, ['2026-11']);
    expect(r.days.length, 30);
  });

  test('last week of month: also next month', () async {
    final asked = <String>[];
    final r = await loadDays(fakeRepo(asked), 'SGR01', DateTime(2026, 11, 28));
    expect(asked, ['2026-11', '2026-12']);
    expect(r.days.length, 30 + 31);
    expect(r.days.last.date, DateTime(2026, 12, 31));
  });

  test('December rolls over to January', () async {
    final asked = <String>[];
    await loadDays(fakeRepo(asked), 'SGR01', DateTime(2026, 12, 30));
    expect(asked, ['2026-12', '2027-01']);
  });

  test('next month not published yet: still returns this month', () async {
    final asked = <String>[];
    final r = await loadDays(
      fakeRepo(asked, missing: {12}),
      'SGR01',
      DateTime(2026, 11, 28),
    );
    expect(r.days.length, 30);
  });
}
