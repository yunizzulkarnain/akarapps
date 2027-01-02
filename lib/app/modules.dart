import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'lang.dart';

import '../features/cash/screens/bills_screen.dart';
import '../features/cash/screens/cash_home_screen.dart';
import '../features/cash/screens/entry_edit_screen.dart';
import '../features/keluarga/screens/keluarga_home_screen.dart';
import '../features/solat/screens/today_screen.dart';

/// One tool inside AkarApps, shown as a tile on the home screen.
class AppModule {
  final String id; // also used in widget links, e.g. akarapps://solat
  final String Function() _title; // functions: text follows the language
  final String Function() _subtitle;
  final IconData icon;
  final WidgetBuilder builder; // the module's first screen

  /// Optional: the screen for a deeper widget link such as
  /// akarapps://cash/add?cat=x. Return null to open [builder] instead.
  final Widget? Function(Uri link)? linkBuilder;

  /// False = phone only (hidden on the web version at akarapps.pages.dev/akar-cash).
  final bool onWeb;

  String get title => _title();
  String get subtitle => _subtitle();

  const AppModule(
    this.id,
    this._title,
    this._subtitle,
    this.icon,
    this.builder, {
    this.linkBuilder,
    this.onWeb = true,
  });

  /// Screens to open for a widget link, bottom first. A deeper link (e.g.
  /// "add entry") opens on top of the module's main screen, so saving or
  /// going back lands in the module, not on the AkarApps home.
  List<WidgetBuilder> screensFor(Uri link) {
    final deeper = linkBuilder?.call(link);
    return [builder, if (deeper != null) (_) => deeper];
  }
}

/// All modules. To add a tool: make a folder in `lib/features/` and add a line here.
final modules = <AppModule>[
  AppModule(
    'solat',
    () => tr('Prayer Times', 'Waktu Solat'),
    () => tr('JAKIM prayer times & widget', 'Waktu solat JAKIM & widget'),
    Icons.access_time,
    (_) => const TodayScreen(),
    // JAKIM's site cannot be called from a browser page (CORS), and the
    // widget is Android-only.
    onWeb: false,
  ),
  AppModule(
    'cash',
    () => 'AkarCash',
    () => tr('Daily spending & accounts', 'Belanja harian & akaun'),
    Icons.account_balance_wallet,
    (_) => const CashHomeScreen(),
    // Widget quick-add buttons: akarapps://cash/add?cat=<category id>
    linkBuilder: (link) => link.path == '/entry'
        ? EntryByIdScreen(id: link.queryParameters['id'] ?? '')
        : link.path == '/bills'
        ? BillsScreen(month: DateTime.now())
        : link.path == '/add'
        ? EntryEditScreen(presetCategoryId: link.queryParameters['cat'])
        : null,
  ),
  AppModule(
    'keluarga',
    () => 'AkarKeluarga',
    () => tr('Family tree & birthdays', 'Salasilah & hari jadi keluarga'),
    Icons.diversity_3,
    (_) => const KeluargaHomeScreen(),
  ),
];

/// Web pages, each opening one module on its own, e.g.
/// akarapps.pages.dev/akar-keluarga/ (see tool/deploy_web.sh).
const webPaths = {'akar-cash': 'cash', 'akar-keluarga': 'keluarga'};

/// On the web: the module for the page's address (AkarCash if the address
/// is not one of [webPaths]). Null on the phone.
AppModule? moduleForWebPath(Uri address) {
  final first = address.pathSegments.isEmpty ? '' : address.pathSegments.first;
  return moduleById(webPaths[first] ?? 'cash');
}

/// Modules shown on this platform.
List<AppModule> get visibleModules =>
    kIsWeb ? modules.where((m) => m.onWeb).toList() : modules;

AppModule? moduleById(String? id) {
  for (final m in modules) {
    if (m.id == id) return m;
  }
  return null;
}
