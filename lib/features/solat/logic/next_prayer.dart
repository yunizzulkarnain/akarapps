import '../../../app/lang.dart';
import '../models/prayer_day.dart';

/// The next of the five daily prayers after a given moment.
class NextPrayer {
  final String name; // e.g. "Asr" (app language)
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

/// "2 h 15 min" / "2 jam 15 min", "45 min", "under 1 min" / "kurang 1 min".
String countdownText(Duration left) {
  final mins = left.inMinutes;
  if (mins < 1) return tr('under 1 min', 'kurang 1 min');
  final h = mins ~/ 60, m = mins % 60;
  final hr = tr('h', 'jam');
  if (h == 0) return '$m min';
  return m == 0 ? '$h $hr' : '$h $hr $m min';
}

// ---- Date text (kept here to avoid adding the intl package) ----

const _daysEn = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _daysMs = [
  'Isnin',
  'Selasa',
  'Rabu',
  'Khamis',
  'Jumaat',
  'Sabtu',
  'Ahad',
];
const _monthsEn = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const _monthsMs = [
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
const _hijriEn = [
  'Muharram',
  'Safar',
  'Rabi al-Awwal',
  'Rabi al-Thani',
  'Jumada al-Awwal',
  'Jumada al-Thani',
  'Rajab',
  "Sha'ban",
  'Ramadan',
  'Shawwal',
  "Dhu al-Qa'dah",
  'Dhu al-Hijjah',
];
const _hijriMs = [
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

/// "Saturday, 28 November 2026" / "Sabtu, 28 November 2026"
String longDate(DateTime d) {
  final days = Lang.isMalay ? _daysMs : _daysEn;
  final months = Lang.isMalay ? _monthsMs : _monthsEn;
  return '${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]} ${d.year}';
}

/// "1448-05-21" -> "21 Jumada al-Awwal 1448" / "21 Jamadilawal 1448".
/// Returns the input if it can't parse.
String hijriText(String ymd) {
  final p = ymd.split('-');
  if (p.length != 3) return ymd;
  final m = int.tryParse(p[1]), d = int.tryParse(p[2]);
  if (m == null || d == null || m < 1 || m > 12) return ymd;
  return '$d ${(Lang.isMalay ? _hijriMs : _hijriEn)[m - 1]} ${p[0]}';
}

/// "13:05"
String hhmm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
