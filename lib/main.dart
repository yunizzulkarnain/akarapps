import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import 'app/background.dart';
import 'app/home_screen.dart';
import 'app/modules.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerDailyJobs(); // background work for all modules; no need to wait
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

  @override
  void initState() {
    super.initState();
    // Tapping a home screen widget opens its module directly
    // (the widget sends a link like akarapps://solat).
    HomeWidget.initiallyLaunchedFromHomeWidget()
        .then(_openFromWidget)
        .catchError((_) {});
    HomeWidget.widgetClicked.listen(_openFromWidget, onError: (_) {});
  }

  void _openFromWidget(Uri? uri) {
    final module = moduleById(uri?.host);
    if (uri == null || module == null) return;
    _nav.currentState?.push(
      MaterialPageRoute(builder: (c) => module.screenFor(c, uri)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _nav,
      title: 'AkarApps',
      theme: ThemeData(colorSchemeSeed: _wood, useMaterial3: true),
      darkTheme: ThemeData(
        colorSchemeSeed: _wood,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}
