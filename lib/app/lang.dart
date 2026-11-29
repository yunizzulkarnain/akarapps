import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App language. English is the default; Malay is the second option.
///
/// Every piece of UI text is written as `tr('English', 'Melayu')`, so both
/// languages sit side by side in the code. (Flutter's ARB/intl tooling is
/// better for many languages; two is simpler this way.)
enum AppLang { en, ms }

class Lang {
  static const _key = 'app_lang';

  /// Current language. The app rebuilds when this changes.
  static final current = ValueNotifier<AppLang>(AppLang.en);

  static bool get isMalay => current.value == AppLang.ms;

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      current.value = prefs.getString(_key) == 'ms' ? AppLang.ms : AppLang.en;
    } catch (_) {
      // No storage (tests): stay English.
    }
  }

  static Future<void> set(AppLang lang) async {
    current.value = lang;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, lang.name);
  }
}

/// Picks the text for the current language.
String tr(String en, String ms) => Lang.isMalay ? ms : en;
