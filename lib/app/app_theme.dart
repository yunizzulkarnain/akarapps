import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'lang.dart';
import 'look.dart';

/// Screen changes without snapshot images. Android's default transition
/// takes a picture of each screen to animate it; on some phones (Redmi,
/// Android 16, OpenGL) Flutter's graphics engine crashes making that picture
/// (impeller BlitCopyBufferToTexture via CreateSnapshotSurface), which was
/// the "AkarApps has stopped" when opening a screen, e.g. from the widget.
/// Every theme must keep this.
const noSnapshots = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: PredictiveBackPageTransitionsBuilder(
      allowSnapshotting: false,
    ),
  },
);

/// One look for the whole app. To add a theme: write a new [AppThemeSpec]
/// and add it to [appThemes]; Settings lists it automatically.
class AppThemeSpec {
  final String id; // saved in settings, never change it once shipped
  final String Function() name;
  final String Function() description;
  final Color swatch; // shown in the picker
  final ThemeData light;
  final ThemeData dark;

  /// The theme's extra look (sunk cards, pill tabs, money colours).
  AppLook get look => dark.extension<AppLook>() ?? const AppLook();

  /// system = follow the phone's light/dark setting; dark = always dark.
  final ThemeMode mode;

  const AppThemeSpec({
    required this.id,
    required this.name,
    required this.description,
    required this.swatch,
    required this.light,
    required this.dark,
    this.mode = ThemeMode.system,
  });
}

/// Old-wood brown from the logo: the original look.
const woodBrown = Color(0xFF7A4A24);

ThemeData _wood(Brightness b) => ThemeData(
  colorSchemeSeed: woodBrown,
  brightness: b,
  useMaterial3: true,
  pageTransitionsTheme: noSnapshots,
);

/// Slate: the XNTR desktop look. Dark slate, purple actions, coral and
/// orange accents, rounded cards and pill buttons.
class SlateColors {
  static const base = Color(0xFF2B303B); // screen
  static const lowest = Color(0xFF1F232B); // inputs, sunk boxes
  static const low = Color(0xFF232730); // cards
  static const mid = Color(0xFF272B35);
  static const high = Color(0xFF313644);
  static const highest = Color(0xFF3A4050); // chips, tracks, borders
  static const outline = Color(0xFF596071);
  static const text = Color(0xFFF2F3F5);
  static const muted = Color(0xFFA9AFBB);
  static const purple = Color(0xFF6C5CE0); // main buttons
  static const purpleLight = Color(0xFFA99CF0); // links, labels
  static const coral = Color(0xFFEF8F72);
  static const orange = Color(0xFFF5A623);
  static const green = Color(0xFF8FD16A);
}

ThemeData _slate() {
  final scheme = const ColorScheme.dark(
    primary: SlateColors.purpleLight,
    onPrimary: Color(0xFF1B1640),
    primaryContainer: SlateColors.purple,
    onPrimaryContainer: Colors.white,
    secondary: SlateColors.coral,
    onSecondary: Color(0xFF3A1409),
    secondaryContainer: Color(0xFF4A3A3A),
    onSecondaryContainer: SlateColors.text,
    tertiary: SlateColors.orange,
    onTertiary: Color(0xFF3A2500),
    error: Color(0xFFF2777A),
    surface: SlateColors.base,
    onSurface: SlateColors.text,
    onSurfaceVariant: SlateColors.muted,
    surfaceContainerLowest: SlateColors.lowest,
    surfaceContainerLow: SlateColors.low,
    surfaceContainer: SlateColors.mid,
    surfaceContainerHigh: SlateColors.high,
    surfaceContainerHighest: SlateColors.highest,
    outline: SlateColors.outline,
    outlineVariant: SlateColors.highest,
  );
  const pill = StadiumBorder();
  final roundBox = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(20),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    extensions: const [
      AppLook(
        sunken: true,
        pillTabs: true,
        rings: true,
        income: SlateColors.green,
        expense: SlateColors.coral,
      ),
    ],
    scaffoldBackgroundColor: SlateColors.base,
    pageTransitionsTheme: noSnapshots,
    appBarTheme: const AppBarTheme(
      backgroundColor: SlateColors.base,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: SlateColors.low,
      surfaceTintColor: Colors.transparent,
      shape: roundBox.copyWith(
        side: const BorderSide(color: SlateColors.highest),
      ),
    ),
    dividerTheme: const DividerThemeData(color: SlateColors.highest),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: SlateColors.purple,
        foregroundColor: Colors.white,
        shape: pill,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: SlateColors.text,
        backgroundColor: SlateColors.highest,
        side: const BorderSide(color: SlateColors.outline),
        shape: pill,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: SlateColors.purpleLight,
        shape: pill,
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: SlateColors.purple,
      foregroundColor: Colors.white,
      shape: StadiumBorder(),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: SlateColors.highest,
      selectedColor: const Color(0xFFC3E59C),
      side: const BorderSide(color: SlateColors.outline),
      shape: pill,
      labelStyle: const TextStyle(color: SlateColors.text),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: SlateColors.lowest,
        selectedBackgroundColor: SlateColors.purple,
        selectedForegroundColor: Colors.white,
        side: const BorderSide(color: SlateColors.highest),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: SlateColors.lowest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: SlateColors.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: SlateColors.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: SlateColors.purpleLight,
          width: 1.5,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: SlateColors.low,
      indicatorColor: Color(0xFF453C8A),
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: SlateColors.low,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: SlateColors.low,
      surfaceTintColor: Colors.transparent,
      shape: roundBox,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: SlateColors.high,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: SlateColors.highest,
      contentTextStyle: TextStyle(color: SlateColors.text),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: SlateColors.orange,
      linearTrackColor: SlateColors.highest,
    ),
    listTileTheme: const ListTileThemeData(iconColor: SlateColors.muted),
  );
}

final List<AppThemeSpec> appThemes = [
  AppThemeSpec(
    id: 'wood',
    name: () => tr('Wood', 'Kayu'),
    description: () => tr(
      'The original brown. Light or dark, like the phone.',
      'Coklat asal. Cerah atau gelap, ikut telefon.',
    ),
    swatch: woodBrown,
    light: _wood(Brightness.light),
    dark: _wood(Brightness.dark),
  ),
  AppThemeSpec(
    id: 'slate',
    name: () => tr('Slate', 'Batu tulis'),
    description: () => tr(
      'Dark slate with purple and coral, like XNTR.',
      'Kelabu gelap dengan ungu dan koral, seperti XNTR.',
    ),
    swatch: SlateColors.purple,
    light: _slate(),
    dark: _slate(),
    mode: ThemeMode.dark,
  ),
];

/// The chosen theme, remembered on the device. The app rebuilds when it
/// changes.
class AppTheme {
  static const _key = 'app_theme';
  static const defaultId = 'slate';
  static final current = ValueNotifier<String>(defaultId);

  static AppThemeSpec byId(String id) =>
      appThemes.firstWhere((t) => t.id == id, orElse: () => appThemes.first);

  static AppThemeSpec get spec => byId(current.value);

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getString(_key);
      if (id != null && appThemes.any((t) => t.id == id)) current.value = id;
    } catch (_) {
      // No storage (tests): keep the default.
    }
  }

  static Future<void> set(String id) async {
    current.value = id;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, id);
    } catch (_) {}
  }
}

/// Bottom sheet listing every theme; tapping one switches at once.
Future<void> pickTheme(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  builder: (c) => SafeArea(
    child: ValueListenableBuilder(
      valueListenable: AppTheme.current,
      builder: (c, id, _) => ListView(
        shrinkWrap: true,
        children: [
          for (final t in appThemes)
            ListTile(
              leading: CircleAvatar(backgroundColor: t.swatch, radius: 14),
              title: Text(t.name()),
              subtitle: Text(t.description()),
              trailing: t.id == id ? const Icon(Icons.check) : null,
              selected: t.id == id,
              onTap: () => AppTheme.set(t.id),
            ),
        ],
      ),
    ),
  ),
);
