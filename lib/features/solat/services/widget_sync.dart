import 'dart:convert';

import 'package:home_widget/home_widget.dart';

import '../../../app/lang.dart';
import '../logic/next_prayer.dart';
import '../models/prayer_day.dart';

/// Sends solat times to the home screen widget.
///
/// The widget (android/.../SolatWidgetProvider.kt) reads the JSON saved here
/// and works out the next prayer by itself, so it stays correct even when
/// the app is closed.
class WidgetSync {
  static const provider = 'com.akarapps.hub.SolatWidgetProvider';

  /// Saves today and the coming days, redraws the widget, and asks Android to
  /// redraw it again at every prayer time, Syuruk and midnight.
  /// Never throws: a widget problem must not break the app.
  static Future<void> push(
    String zone,
    List<PrayerDay> days, {
    String? place,
  }) async {
    try {
      await HomeWidget.saveWidgetData<String>(
        'solat_json',
        buildJson(zone, days, DateTime.now(), place: place),
      );
      await HomeWidget.updateWidget(qualifiedAndroidName: provider);

      final now = DateTime.now();
      final times = <DateTime>[
        for (final d in days) ...[
          ...d.fivePrayers.values,
          d.syuruk, // 5x1 widget: Subuh highlight ends at Syuruk
          d.date.add(const Duration(days: 1)), // midnight after this day
        ],
      ].where((t) => t.isAfter(now)).toList()..sort();
      await HomeWidget.scheduleWidgetUpdates(
        times,
        qualifiedAndroidName: provider,
      );
    } catch (_) {
      // No widget support (e.g. in tests): ignore.
    }
  }

  /// The JSON the widget reads. Only days from today onward are included.
  static String buildJson(
    String zone,
    List<PrayerDay> days,
    DateTime now, {
    String? place,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    return jsonEncode({
      'zone': zone,
      'place': place ?? zone, // shown in the widget, e.g. "Kajang"
      // Widget texts in the app language (Kotlin has English defaults).
      'names': [
        tr('Fajr', 'Subuh'),
        tr('Dhuhr', 'Zohor'),
        tr('Asr', 'Asar'),
        'Maghrib',
        tr('Isha', 'Isyak'),
      ],
      'inFormat': tr('in %s', 'dalam %s'),
      'days': [
        for (final d in days)
          if (!d.date.isBefore(today))
            {
              ...d.toJson(),
              'dateText': longDate(d.date),
              'hijriText': hijriText(d.hijri),
            },
      ],
    });
  }
}
