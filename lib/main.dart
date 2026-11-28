import 'package:material_ui/material_ui.dart';

import 'screens/today_screen.dart';

void main() => runApp(const SolatApp());

class SolatApp extends StatelessWidget {
  const SolatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AkarApps Solat',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.teal,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: const TodayScreen(),
    );
  }
}
