import 'dart:ui' show PlatformDispatcher;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import 'app/background.dart';
import 'app/crash_report.dart';
import 'app/lang.dart';
import 'app/home_screen.dart';
import 'app/modules.dart';
import 'features/solat/services/prayer_notifications.dart';
import 'features/cash/cloud/cash_cloud.dart';
import 'features/cash/logic/amount_mask.dart';
import 'features/cash/services/bill_notifications.dart';
import 'features/cash/services/cash_book.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Lang.load();
  await AmountMask.load();
  if (!kIsWeb) await _startCrashReports();
  // Background work for all modules (Android only); no need to wait.
  if (!kIsWeb) registerDailyJobs();
  runApp(const AkarApps());
  // AkarCash auto-sync on from the start (not only once its screen opens),
  // so a quick add from the home screen widget reaches the cloud too.
  CashBook.open().then(CashCloud.instance.attach).catchError((_) {});
  // Reminders for monthly payments (if turned on in Monthly payments).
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

/// Screen changes without snapshot images. Android's default transition
/// takes a picture of each screen to animate it; on some phones (Redmi,
/// Android 16, OpenGL) Flutter's graphics engine crashes making that picture
/// (impeller BlitCopyBufferToTexture via CreateSnapshotSurface), which was
/// the "AkarApps has stopped" when opening a screen, e.g. from the widget.
const _noSnapshots = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: PredictiveBackPageTransitionsBuilder(
      allowSnapshotting: false,
    ),
  },
);

/// Old-wood brown from the logo, used to colour the whole app.
const _wood = Color(0xFF7A4A24);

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
      listenable: Lang.current,
      builder: (context, _) => _app(),
    );
  }

  Widget _app() {
    return MaterialApp(
      navigatorKey: _nav,
      title: _webModule?.title ?? 'AkarApps',
      theme: ThemeData(
        colorSchemeSeed: _wood,
        useMaterial3: true,
        pageTransitionsTheme: _noSnapshots,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: _wood,
        brightness: Brightness.dark,
        useMaterial3: true,
        pageTransitionsTheme: _noSnapshots,
      ),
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
