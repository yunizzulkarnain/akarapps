import '../../../app/lang.dart';

/// Solat times for one day in one zone.
///
/// Times are stored as Malaysia local time (UTC+8). The app assumes the
/// phone's clock is set to Malaysia time.
class PrayerDay {
  final DateTime date; // midnight of this day
  final String hijri; // e.g. "1448-05-21"
  final DateTime imsak;
  final DateTime fajr; // Subuh
  final DateTime syuruk;
  final DateTime dhuhr; // Zohor
  final DateTime asr;
  final DateTime maghrib;
  final DateTime isha; // Isyak

  const PrayerDay({
    required this.date,
    required this.hijri,
    required this.imsak,
    required this.fajr,
    required this.syuruk,
    required this.dhuhr,
    required this.asr,
    required this.maghrib,
    required this.isha,
  });

  /// The five daily prayers, in order, named in the app language.
  Map<String, DateTime> get fivePrayers => {
    tr('Fajr', 'Subuh'): fajr,
    tr('Dhuhr', 'Zohor'): dhuhr,
    tr('Asr', 'Asar'): asr,
    'Maghrib': maghrib,
    tr('Isha', 'Isyak'): isha,
  };

  // ---- JSON for the local cache (step 3) and the widget (Day 2) ----
  // Dates as "yyyy-MM-dd", times as "HH:mm" so native code can read them easily.

  Map<String, dynamic> toJson() => {
    'date': _ymd(date),
    'hijri': hijri,
    'imsak': _hm(imsak),
    'fajr': _hm(fajr),
    'syuruk': _hm(syuruk),
    'dhuhr': _hm(dhuhr),
    'asr': _hm(asr),
    'maghrib': _hm(maghrib),
    'isha': _hm(isha),
  };

  factory PrayerDay.fromJson(Map<String, dynamic> j) {
    final d = DateTime.parse(j['date'] as String);
    DateTime t(String key) => atTime(d, j[key] as String);
    return PrayerDay(
      date: d,
      hijri: j['hijri'] as String? ?? '',
      imsak: t('imsak'),
      fajr: t('fajr'),
      syuruk: t('syuruk'),
      dhuhr: t('dhuhr'),
      asr: t('asr'),
      maghrib: t('maghrib'),
      isha: t('isha'),
    );
  }

  /// Combines a day with "HH:mm" or "HH:mm:ss" into one DateTime.
  static DateTime atTime(DateTime day, String hhmm) {
    final p = hhmm.split(':');
    return DateTime(
      day.year,
      day.month,
      day.day,
      int.parse(p[0]),
      int.parse(p[1]),
    );
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _ymd(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
  static String _hm(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';
}
