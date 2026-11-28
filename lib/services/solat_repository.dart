import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/prayer_day.dart';
import 'solat_service.dart';

/// A month of times, plus where it came from.
class MonthResult {
  final List<PrayerDay> days;
  final bool fromCache; // true = read from phone storage, not downloaded now
  final DateTime savedAt; // when this month was downloaded
  const MonthResult(this.days, this.fromCache, this.savedAt);
}

/// The one place the app gets solat times from.
///
/// Rule: use the saved copy if we have it. Only download when the month is
/// missing (or [forceRefresh] is true). If the download fails, fall back to
/// the saved copy, so the app works offline.
class SolatRepository {
  SolatRepository({SolatService? service})
    : _service = service ?? SolatService();

  final SolatService _service;

  /// How many months to keep per phone. Older ones are deleted.
  static const _keepMonths = 3;
  static const _prefix = 'solat_month_';

  Future<MonthResult> getMonth(
    String zone,
    int year,
    int month, {
    bool forceRefresh = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = cacheKey(zone, year, month);
    final cached = _read(prefs, key);

    if (cached != null && !forceRefresh) return cached;

    try {
      final days = await _service.fetchMonth(zone, year, month);
      final now = DateTime.now();
      await prefs.setString(
        key,
        jsonEncode({
          'savedAt': now.toIso8601String(),
          'days': days.map((d) => d.toJson()).toList(),
        }),
      );
      await _prune(prefs);
      return MonthResult(days, false, now);
    } catch (_) {
      // Offline or both APIs down: an old copy is better than nothing.
      if (cached != null) return cached;
      rethrow;
    }
  }

  /// Key looks like "solat_month_SGR01_2026-11".
  static String cacheKey(String zone, int year, int month) =>
      '$_prefix${zone}_$year-${month.toString().padLeft(2, '0')}';

  MonthResult? _read(SharedPreferences prefs, String key) {
    final raw = prefs.getString(key);
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final days = (j['days'] as List)
          .map((d) => PrayerDay.fromJson(d as Map<String, dynamic>))
          .toList();
      return MonthResult(days, true, DateTime.parse(j['savedAt'] as String));
    } catch (_) {
      return null; // corrupt entry: ignore it and download again
    }
  }

  /// Deletes all but the newest [_keepMonths] saved months (any zone).
  Future<void> _prune(SharedPreferences prefs) async {
    final keys = prefs.getKeys().where((k) => k.startsWith(_prefix)).toList();
    if (keys.length <= _keepMonths) return;
    // Sort by "yyyy-MM" at the end of the key, newest first.
    keys.sort(
      (a, b) => b.substring(b.length - 7).compareTo(a.substring(a.length - 7)),
    );
    for (final k in keys.skip(_keepMonths)) {
      await prefs.remove(k);
    }
  }
}
