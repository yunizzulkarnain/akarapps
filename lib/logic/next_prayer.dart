import '../models/prayer_day.dart';

/// The next of the five daily prayers after a given moment.
class NextPrayer {
  final String name; // e.g. "Asar"
  final DateTime time;
  const NextPrayer(this.name, this.time);
}

/// Finds the next prayer after [now] in [days].
///
/// [days] can hold more than one month (e.g. this month + next month), so
/// after Isyak on the last day of a month it still finds tomorrow's Subuh.
/// Returns null if [days] has nothing after [now].
NextPrayer? findNextPrayer(List<PrayerDay> days, DateTime now) {
  NextPrayer? best;
  for (final day in days) {
    for (final e in day.fivePrayers.entries) {
      if (e.value.isAfter(now) &&
          (best == null || e.value.isBefore(best.time))) {
        best = NextPrayer(e.key, e.value);
      }
    }
  }
  return best;
}

/// The PrayerDay for [now]'s date, or null if it is not in [days].
PrayerDay? findToday(List<PrayerDay> days, DateTime now) {
  for (final d in days) {
    if (d.date.year == now.year &&
        d.date.month == now.month &&
        d.date.day == now.day) {
      return d;
    }
  }
  return null;
}

/// "2 jam 15 min", "45 min", or "kurang 1 min".
String countdownText(Duration left) {
  final mins = left.inMinutes;
  if (mins < 1) return 'kurang 1 min';
  final h = mins ~/ 60, m = mins % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h jam' : '$h jam $m min';
}

// ---- Malay date text (kept here to avoid adding the intl package) ----

const _days = ['Isnin', 'Selasa', 'Rabu', 'Khamis', 'Jumaat', 'Sabtu', 'Ahad'];
const _months = [
  'Januari',
  'Februari',
  'Mac',
  'April',
  'Mei',
  'Jun',
  'Julai',
  'Ogos',
  'September',
  'Oktober',
  'November',
  'Disember',
];
const _hijriMonths = [
  'Muharram',
  'Safar',
  'Rabiulawal',
  'Rabiulakhir',
  'Jamadilawal',
  'Jamadilakhir',
  'Rejab',
  'Syaaban',
  'Ramadan',
  'Syawal',
  'Zulkaedah',
  'Zulhijjah',
];

/// "Sabtu, 28 November 2026"
String malayDate(DateTime d) =>
    '${_days[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} ${d.year}';

/// "1448-05-21" -> "21 Jamadilawal 1448". Returns the input if it can't parse.
String hijriText(String ymd) {
  final p = ymd.split('-');
  if (p.length != 3) return ymd;
  final m = int.tryParse(p[1]), d = int.tryParse(p[2]);
  if (m == null || d == null || m < 1 || m > 12) return ymd;
  return '$d ${_hijriMonths[m - 1]} ${p[0]}';
}

/// "13:05"
String hhmm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
