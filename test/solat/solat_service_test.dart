import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:akarapps/features/solat/models/prayer_day.dart';
import 'package:akarapps/features/solat/services/solat_service.dart';

// Builds fake API responses for a 30-day month (November 2026).
String esolatBody(int days) => jsonEncode({
  'prayerTime': [
    for (var d = 1; d <= days; d++)
      {
        'hijri': '1448-05-21',
        'date': '${d.toString().padLeft(2, '0')}-Nov-2026',
        'imsak': '05:38:00',
        'fajr': '05:48:00',
        'syuruk': '06:55:00',
        'dhuhr': '13:00:00',
        'asr': '16:20:00',
        'maghrib': '18:58:00',
        'isha': '20:09:00',
      },
  ],
});

// 1793483280 = 2026-11-01 05:48 Malaysia time (real value from the API).
String waktuBody() => jsonEncode({
  'prayers': [
    for (var d = 1; d <= 30; d++)
      {
        'day': d,
        'hijri': '1448-05-21',
        'imsak': 1793482680 + (d - 1) * 86400,
        'fajr': 1793483280 + (d - 1) * 86400,
        'syuruk': 1793487300 + (d - 1) * 86400,
        'dhuha': 1793488800 + (d - 1) * 86400,
        'dhuhr': 1793509200 + (d - 1) * 86400,
        'asr': 1793521200 + (d - 1) * 86400,
        'maghrib': 1793530680 + (d - 1) * 86400,
        'isha': 1793534940 + (d - 1) * 86400,
      },
  ],
});

void main() {
  test('parses e-Solat, including Malay month names', () {
    final days = SolatService.parseEsolat(
      esolatBody(30).replaceAll('Nov', 'Dis'),
      2026,
      11,
    );
    expect(days.length, 30);
    expect(days.first.fajr, DateTime(2026, 11, 1, 5, 48));
    expect(days.last.isha, DateTime(2026, 11, 30, 20, 9));
  });

  test('parses waktusolat.app Unix times as Malaysia time', () {
    final days = SolatService.parseWaktuSolat(waktuBody(), 2026, 11);
    expect(days.first.fajr, DateTime(2026, 11, 1, 5, 48));
    expect(days.first.maghrib, DateTime(2026, 11, 1, 18, 58));
  });

  test('rejects a partial month', () {
    expect(
      () => SolatService.parseEsolat(esolatBody(12), 2026, 11),
      throwsException,
    );
  });

  test('falls back to waktusolat.app when e-Solat fails', () async {
    final client = MockClient(
      (req) async => req.url.host.contains('e-solat')
          ? http.Response('down', 500)
          : http.Response(waktuBody(), 200),
    );
    final days = await SolatService(client: client)
        .fetchMonth('SGR01', 2026, 11);
    expect(days.length, 30);
  });

  test('throws SolatException when both fail', () async {
    final client = MockClient((_) async => http.Response('down', 500));
    expect(
      SolatService(client: client).fetchMonth('SGR01', 2026, 11),
      throwsA(isA<SolatException>()),
    );
  });

  test('JSON round trip keeps the times', () {
    final day = SolatService.parseEsolat(esolatBody(30), 2026, 11).first;
    final back = PrayerDay.fromJson(day.toJson());
    expect(back.asr, day.asr);
    expect(back.date, day.date);
  });
}
