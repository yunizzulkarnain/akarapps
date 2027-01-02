import 'dart:ui' show PlatformDispatcher;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import 'app/background.dart';
import 'app/crash_report.dart';
import 'app/app_theme.dart';
import 'app/lang.dart';
import 'app/home_screen.dart';
import 'app/modules.dart';
import 'features/solat/services/prayer_notifications.dart';
import 'features/cash/cloud/cash_cloud.dart';
import 'features/cash/logic/amount_mask.dart';
import 'features/cash/services/bill_notifications.dart';
import 'features/cash/services/cash_book.dart';
import 'features/cash/services/receipt_reminders.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Lang.load();
  await AppTheme.load();
  await ReceiptReminders.load();
  await AmountMask.load();
  if (!kIsWeb) await _startCrashReports();
  // Background work for all modules (Android only); no need to wait.
  if (!kIsWeb) registerDailyJobs();
  runApp(const AkarApps());
  // AkarCash auto-sync on from the start (not only once its screen opens),
  // so a quick add from the home screen widget reaches the cloud too.
  CashBook.open().then(CashCloud.instance.attach).catchError((_) {});
  // Reminders for monthly payments (if turned on in Monthly payments).
  // "Snap the receipt" for shops like Lotus (Settings › Receipts to keep).
  if (!kIsWeb) {
    CashBook.open().then(ReceiptReminders.watch).catchError((_) {});
  }
  if (!kIsWeb) CashBook.open().then(BillNotifications.watch).catchError((_) {});
  // Send crash reports saved last time (needs AkarCash sign-in).
  if (!kIsWeb) CrashReport.upload();
}

/// Crash reports to Firebase Crashlytics (Android only). Never blocks start.
Future<void> _startCrashReports() async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  // Our own reports too (lib/app/crash_report.dart), even if Firebase failed.
  FlutterError.onError = (d) {
    CrashReport.record(d.exception, d.stack);
    try {
      FirebaseCrashlytics.instance.recordFlutterFatalError(d);
    } catch (_) {}
  };
  PlatformDispatcher.instance.onError = (e, s) {
    CrashReport.record(e, s);
    try {
      FirebaseCrashlytics.instance.recordError(e, s, fatal: true);
    } catch (_) {}
    return true;
  };
}

class AkarApps extends StatefulWidget {
  const AkarApps({super.key});

  @override
  State<AkarApps> createState() => _AkarAppsState();
}

class _AkarAppsState extends State<AkarApps> {
  final _nav = GlobalKey<NavigatorState>();
  final _webModule = kIsWeb ? moduleForWebPath(Uri.base) : null;

  @override
  void initState() {
    super.initState();
    // Tapping a home screen widget opens its module directly
    // (the widget sends a link like akarapps://solat).
    if (kIsWeb) return; // home screen widgets are Android-only
    HomeWidget.initiallyLaunchedFromHomeWidget()
        .then(_openFromWidget)
        .catchError((_) {});
    HomeWidget.widgetClicked.listen(_openFromWidget, onError: (_) {});
    // Tapping a prayer reminder opens Solat too (payload = module id).
    PrayerNotifications.init(onTap: _openModule)
        .then((_) async {
          _openModule(await PrayerNotifications.launchPayload());
        })
        .catchError((_) {});
  }

  // Payload "solat" or "cash/bills" (module, then a deeper screen).
  void _openModule(String? id) =>
      _openFromWidget(id == null ? null : Uri.tryParse('akarapps://$id'));

  // The same link can arrive twice (on launch and on resume, or from the
  // widget and the notification check). Opening it again would close the
  // screen the user is typing in, so repeats within a few seconds are ignored.
  String? _lastLink;
  DateTime _lastLinkAt = DateTime(2000);

  void _openFromWidget(Uri? uri) {
    CrashReport.log('widget link $uri');
    final module = moduleById(uri?.host);
    if (uri == null || module == null) return;
    final now = DateTime.now();
    if (uri.toString() == _lastLink &&
        now.difference(_lastLinkAt) < const Duration(seconds: 5)) {
      return;
    }
    _lastLink = uri.toString();
    _lastLinkAt = now;
    final nav = _nav.currentState;
    if (nav == null) return;
    // Start from the AkarApps home, then open the module (and the deeper
    // screen, if any) on top. Avoids piling up copies of the same screens.
    nav.popUntil((route) => route.isFirst);
    for (final screen in module.screensFor(uri)) {
      nav.push(MaterialPageRoute(builder: screen));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild everything when the language changes. (The eye button only
    // redraws the AkarCash screens that show amounts, which is much faster.)
    return ListenableBuilder(
      listenable: Listenable.merge([Lang.current, AppTheme.current]),
      builder: (context, _) => _app(),
    );
  }

  Widget _app() {
    return MaterialApp(
      navigatorKey: _nav,
      title: _webModule?.title ?? 'AkarApps',
      // Themes live in app/app_theme.dart; Settings › Theme picks one.
      theme: AppTheme.spec.light,
      darkTheme: AppTheme.spec.dark,
      themeMode: AppTheme.spec.mode,
      // The web version opens one module on its own, picked by the
      // address: akarapps.pages.dev/akar-cash/ or /akar-keluarga/.
      home: _webModule == null
          ? const HomeScreen()
          : Builder(builder: _webModule.builder),
      // On a wide browser window, keep the app phone-width in the middle.
      builder: kIsWeb
          ? (context, child) => ColoredBox(
              color: Theme.of(context).colorScheme.surfaceContainerLowest,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: child,
                ),
              ),
            )
          // Phone: Android draws its own buttons over the app's bottom
          // edge (edge-to-edge), so keep every screen above them.
          : (context, child) => ColoredBox(
              color: Theme.of(context).colorScheme.surface,
              child: SafeArea(top: false, child: child!),
            ),
    );
  }
}
