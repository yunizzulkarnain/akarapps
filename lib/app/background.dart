import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../features/cash/services/bill_notifications.dart';
import '../features/keluarga/services/keluarga_widget_sync.dart';
import '../features/solat/services/background_refresh.dart';
import 'lang.dart';

/// One daily background job (Android WorkManager) for the whole app.
/// Each module adds its own work to [_dailyJobs]. A failing module does not
/// stop the others.
///
/// To add a module's job: write a `Future<void> refreshX()` in the module
/// and add it to the list below.
final List<Future<void> Function()> _dailyJobs = [
  refreshSolat,
  refreshKeluargaWidget,
  BillNotifications.refresh,
];

const _taskName = 'akarapps-daily-refresh';

/// Entry point Android calls in the background. Must be a top-level function
/// with this annotation so release builds keep it.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    await Lang.load(); // widget text in the user's language
    var allOk = true;
    for (final job in _dailyJobs) {
      try {
        await job();
      } catch (_) {
        allOk = false;
      }
    }
    return allOk; // false = WorkManager retries later
  });
}

/// Call once at app start. Safe to call every time (it replaces the old job).
Future<void> registerDailyJobs() async {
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
