import 'solat_loader.dart';
import 'solat_repository.dart';
import 'widget_sync.dart';
import 'zone_store.dart';

/// Solat's daily background work (run by lib/app/background.dart):
///  - makes sure this month is saved,
///  - downloads next month in the last week of the month,
///  - pushes the times to the home screen widget.
Future<void> refreshSolat() async {
  final zone = await ZoneStore.load();
  if (zone == null) return; // user has not picked a zone yet
  final loaded = await loadDays(SolatRepository(), zone, DateTime.now());
  await WidgetSync.push(zone, loaded.days, place: await ZoneStore.loadPlace());
}
