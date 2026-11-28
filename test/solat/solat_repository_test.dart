import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:akarapps/features/solat/services/solat_repository.dart';
import 'package:akarapps/features/solat/services/solat_service.dart';

String esolatBody(int days, {String fajr = '05:48:00'}) => jsonEncode({
  'prayerTime': [
    for (var d = 1; d <= days; d++)
      {
        'hijri': '1448-05-21',
        'date': '${d.toString().padLeft(2, '0')}-Nov-2026',
        'imsak': '05:38:00',
        'fajr': fajr,
        'syuruk': '06:55:00',
        'dhuhr': '13:00:00',
        'asr': '16:20:00',
        'maghrib': '18:58:00',
        'isha': '20:09:00',
      },
  ],
});

/// Fake network. Set [online] false to make every request fail.
class FakeNet {
  bool online = true;
  int calls = 0;
  String fajr = '05:48:00';
  SolatRepository repo() => SolatRepository(
    service: SolatService(
      client: MockClient((req) async {
        calls++;
        if (!online) throw http.ClientException('offline');
        // Return as many days as the request asks for (dateend=yyyy-MM-dd).
        final lastDay = int.parse(
          Uri.splitQueryString(req.body)['dateend']!.substring(8),
        );
        final body = req.url.host.contains('e-solat')
            ? esolatBody(lastDay, fajr: fajr)
            : 'x';
        return http.Response(body, 200);
      }),
    ),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('first call downloads, second call uses the cache', () async {
    final net = FakeNet();
    final a = await net.repo().getMonth('SGR01', 2026, 11);
    final b = await net.repo().getMonth('SGR01', 2026, 11);
    expect(a.fromCache, false);
    expect(b.fromCache, true);
    expect(b.days.first.fajr, DateTime(2026, 11, 1, 5, 48));
    expect(net.calls, 1);
  });

  test('works offline after one download', () async {
    final net = FakeNet();
    await net.repo().getMonth('SGR01', 2026, 11);
    net.online = false;
    final r = await net.repo().getMonth('SGR01', 2026, 11, forceRefresh: true);
    expect(r.fromCache, true);
    expect(r.days.length, 30);
  });

  test('offline with no cache throws', () async {
    final net = FakeNet()..online = false;
    expect(
      net.repo().getMonth('SGR01', 2026, 11),
      throwsA(isA<SolatException>()),
    );
  });

  test('forceRefresh replaces the saved copy', () async {
    final net = FakeNet();
    await net.repo().getMonth('SGR01', 2026, 11);
    net.fajr = '05:50:00';
    await net.repo().getMonth('SGR01', 2026, 11, forceRefresh: true);
    final r = await net.repo().getMonth('SGR01', 2026, 11);
    expect(r.days.first.fajr, DateTime(2026, 11, 1, 5, 50));
  });

  test('zones are cached separately', () async {
    final net = FakeNet();
    await net.repo().getMonth('SGR01', 2026, 11);
    await net.repo().getMonth('WLY01', 2026, 11);
    expect(net.calls, 2);
  });

  test('keeps only the newest 3 months', () async {
    final net = FakeNet();
    // Pretend 4 months are already saved (copy one real entry under other keys).
    await net.repo().getMonth('SGR01', 2026, 11);
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(SolatRepository.cacheKey('SGR01', 2026, 11))!;
    for (final m in [8, 9, 10]) {
      await prefs.setString(SolatRepository.cacheKey('SGR01', 2026, m), saved);
    }
    await net.repo().getMonth('SGR01', 2026, 12, forceRefresh: true);
    final keys =
        prefs.getKeys().where((k) => k.startsWith('solat_month_')).toList()
          ..sort();
    expect(keys, [
      'solat_month_SGR01_2026-10',
      'solat_month_SGR01_2026-11',
      'solat_month_SGR01_2026-12',
    ]);
  });
}
