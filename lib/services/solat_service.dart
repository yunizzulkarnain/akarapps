import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/prayer_day.dart';

/// Thrown when neither data source returns a usable month.
class SolatException implements Exception {
  final String message;
  SolatException(this.message);
  @override
  String toString() => 'SolatException: $message';
}

/// Downloads a whole month of solat times for one JAKIM zone (e.g. "SGR01").
///
/// Tries JAKIM e-Solat first. If that fails, falls back to waktusolat.app.
class SolatService {
  SolatService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _timeout = Duration(seconds: 15);

  Future<List<PrayerDay>> fetchMonth(String zone, int year, int month) async {
    try {
      return await _fromEsolat(zone, year, month);
    } catch (e) {
      // e-Solat is unofficial and sometimes down; try the backup source.
      try {
        return await _fromWaktuSolat(zone, year, month);
      } catch (e2) {
        throw SolatException(
          'Both sources failed. e-Solat: $e | waktusolat: $e2',
        );
      }
    }
  }

  // ---------------- Source 1: JAKIM e-Solat ----------------

  Future<List<PrayerDay>> _fromEsolat(String zone, int year, int month) async {
    final last = DateTime(year, month + 1, 0).day; // last day of month
    final uri = Uri.parse(
      'https://www.e-solat.gov.my/index.php'
      '?r=esolatApi/takwimsolat&period=duration&zone=$zone',
    );
    final res = await _client
        .post(
          uri,
          body: {
            'datestart': '$year-${_two(month)}-01',
            'dateend': '$year-${_two(month)}-${_two(last)}',
          },
        )
        .timeout(_timeout);
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    return parseEsolat(res.body, year, month);
  }

  /// Parses an e-Solat response. Public so tests can use it.
  static List<PrayerDay> parseEsolat(String body, int year, int month) {
    final list = (jsonDecode(body)['prayerTime'] as List?) ?? const [];
    final days = list.map((raw) {
      final m = raw as Map<String, dynamic>;
      // Date looks like "01-Dis-2026" (Malay month names), so only read the day number.
      final day = DateTime(
        year,
        month,
        int.parse((m['date'] as String).split('-')[0]),
      );
      DateTime t(String key) => PrayerDay.atTime(day, m[key] as String);
      return PrayerDay(
        date: day,
        hijri: m['hijri'] as String? ?? '',
        imsak: t('imsak'),
        fajr: t('fajr'),
        syuruk: t('syuruk'),
        dhuhr: t('dhuhr'),
        asr: t('asr'),
        maghrib: t('maghrib'),
        isha: t('isha'),
      );
    }).toList();
    _checkFullMonth(days, year, month);
    return days;
  }

  // ---------------- Source 2: waktusolat.app (backup) ----------------

  Future<List<PrayerDay>> _fromWaktuSolat(
    String zone,
    int year,
    int month,
  ) async {
    final uri = Uri.parse(
      'https://api.waktusolat.app/v2/solat/$zone?year=$year&month=$month',
    );
    final res = await _client.get(uri).timeout(_timeout);
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    return parseWaktuSolat(res.body, year, month);
  }

  /// Parses a waktusolat.app response. Public so tests can use it.
  static List<PrayerDay> parseWaktuSolat(String body, int year, int month) {
    final list = (jsonDecode(body)['prayers'] as List?) ?? const [];
    final days = list.map((raw) {
      final m = raw as Map<String, dynamic>;
      final day = DateTime(year, month, m['day'] as int);
      // Times are Unix seconds. Convert to Malaysia time (UTC+8) ourselves,
      // so the result does not depend on the phone's time zone setting.
      DateTime t(String key) {
        final my = DateTime.fromMillisecondsSinceEpoch(
          (m[key] as int) * 1000,
          isUtc: true,
        ).add(const Duration(hours: 8));
        return DateTime(day.year, day.month, day.day, my.hour, my.minute);
      }

      return PrayerDay(
        date: day,
        hijri: m['hijri'] as String? ?? '',
        imsak: t('imsak'),
        fajr: t('fajr'),
        syuruk: t('syuruk'),
        dhuhr: t('dhuhr'),
        asr: t('asr'),
        maghrib: t('maghrib'),
        isha: t('isha'),
      );
    }).toList();
    _checkFullMonth(days, year, month);
    return days;
  }

  // ---------------- Helpers ----------------

  /// A half month would break the widget later, so treat it as a failure.
  static void _checkFullMonth(List<PrayerDay> days, int year, int month) {
    final expected = DateTime(year, month + 1, 0).day;
    if (days.length != expected) {
      throw Exception('Expected $expected days, got ${days.length}');
    }
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
}
