import 'package:material_ui/material_ui.dart';

import '../features/solat/screens/today_screen.dart';

/// One tool inside AkarApps, shown as a tile on the home screen.
class AppModule {
  final String id; // also used in widget links, e.g. akarapps://solat
  final String title;
  final String subtitle;
  final IconData icon;
  final WidgetBuilder builder; // the module's first screen
  const AppModule(this.id, this.title, this.subtitle, this.icon, this.builder);
}

/// All modules. To add a tool: make a folder in `lib/features/` and add a line here.
final modules = <AppModule>[
  AppModule(
    'solat',
    'Waktu Solat',
    'Waktu solat JAKIM & widget',
    Icons.access_time,
    (_) => const TodayScreen(),
  ),
];

AppModule? moduleById(String? id) {
  for (final m in modules) {
    if (m.id == id) return m;
  }
  return null;
}
