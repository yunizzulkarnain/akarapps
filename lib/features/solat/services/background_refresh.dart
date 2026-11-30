import 'prayer_notifications.dart';
import 'solat_loader.dart';
import 'solat_repository.dart';
import 'widget_sync.dart';
import 'zone_store.dart';

/// Solat's daily background work (run by lib/app/background.dart):
///  - makes sure this month is saved,
///  - downloads next month in the last week of the month,
///  - pushes the times to the home screen widget,
///  - schedules the next week of prayer reminders.
Future<void> refreshSolat() async {
  final zone = await ZoneStore.load();
  if (zone == null) return; // user has not picked a zone yet
  final loaded = await loadDays(SolatRepository(), zone, DateTime.now());
  final place = await ZoneStore.loadPlace();
  await WidgetSync.push(zone, loaded.days, place: place);
  // Keep a week of reminders scheduled (if the user turned them on).
  await PrayerNotifications.reschedule(loaded.days, place: place);
}
