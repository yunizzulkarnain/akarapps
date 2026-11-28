import '../models/prayer_day.dart';
import 'solat_repository.dart';

/// What the app and the background job both need: this month, plus next
/// month when we are near the end of the month.
class LoadedDays {
  final MonthResult thisMonth; // for "saved at" info
  final List<PrayerDay> days; // this month (+ next month if near month end)
  const LoadedDays(this.thisMonth, this.days);
}

/// Start fetching next month this many days before the month ends.
/// JAKIM usually publishes next month well before that.
const nextMonthLeadDays = 7;

/// Loads this month (cache first). In the last [nextMonthLeadDays] days of a
/// month it also loads next month, so the widget never runs out of days.
/// Throws only if this month is unavailable (offline with no saved copy).
Future<LoadedDays> loadDays(
  SolatRepository repo,
  String zone,
  DateTime now, {
  bool force = false,
}) async {
  final info = await repo.getMonth(
    zone,
    now.year,
    now.month,
    forceRefresh: force,
  );
  final days = [...info.days];
  final lastDay = DateTime(now.year, now.month + 1, 0).day;
  if (lastDay - now.day < nextMonthLeadDays) {
    final next = DateTime(
      now.year,
      now.month + 1,
    ); // handles December -> January
    try {
      days.addAll((await repo.getMonth(zone, next.year, next.month)).days);
    } catch (_) {
      // Not published yet or offline: the next run will try again.
    }
  }
  return LoadedDays(info, days);
}
