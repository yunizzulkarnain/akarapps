import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import 'solat_loader.dart';
import 'solat_repository.dart';
import 'widget_sync.dart';
import 'zone_store.dart';

/// Daily background job (Android WorkManager) that keeps the widget fed
/// even if the app is never opened:
///  - makes sure this month is saved,
///  - downloads next month in the last week of the month,
///  - pushes the times to the widget.

const _taskName = 'solat-daily-refresh';

/// Entry point Android calls in the background. Must be a top-level function
/// with this annotation so release builds keep it.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await runRefresh();
      return true;
    } catch (_) {
      return false; // WorkManager will retry later
    }
  });
}

/// Call once at app start. Safe to call every time (it replaces the old job).
Future<void> registerDailyRefresh() async {
  try {
    await Workmanager().initialize(callbackDispatcher);
    await Workmanager().registerPeriodicTask(
      _taskName,
      _taskName,
      frequency: const Duration(hours: 24),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    );
  } catch (_) {
    // Not supported (e.g. tests): the app still works, only without the job.
  }
}

/// The actual work. Also used by the app on start-up.
Future<void> runRefresh() async {
  WidgetsFlutterBinding.ensureInitialized();
  final zone = await ZoneStore.load();
  if (zone == null) return; // user has not picked a zone yet
  final loaded = await loadDays(SolatRepository(), zone, DateTime.now());
  await WidgetSync.push(zone, loaded.days);
}
