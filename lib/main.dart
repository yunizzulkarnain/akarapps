import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import 'app/background.dart';
import 'app/lang.dart';
import 'app/home_screen.dart';
import 'app/modules.dart';
import 'features/solat/services/prayer_notifications.dart';
import 'features/cash/logic/amount_mask.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Lang.load();
  await AmountMask.load();
  // Background work for all modules (Android only); no need to wait.
  if (!kIsWeb) registerDailyJobs();
  runApp(const AkarApps());
}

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

  void _openModule(String? id) =>
      _openFromWidget(id == null ? null : Uri(host: id));

  void _openFromWidget(Uri? uri) {
    final module = moduleById(uri?.host);
    if (uri == null || module == null) return;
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
    // Rebuild everything when the language changes or amounts are
    // hidden/shown: both change text on every screen.
    return ListenableBuilder(
      listenable: Listenable.merge([Lang.current, AmountMask.hidden]),
      builder: (context, _) => _app(),
    );
  }

  Widget _app() {
    return MaterialApp(
      navigatorKey: _nav,
      title: _webModule?.title ?? 'AkarApps',
      theme: ThemeData(colorSchemeSeed: _wood, useMaterial3: true),
      darkTheme: ThemeData(
        colorSchemeSeed: _wood,
        brightness: Brightness.dark,
        useMaterial3: true,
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
          : null,
    );
  }
}
