import 'package:shared_preferences/shared_preferences.dart';

/// Saves the user's chosen zone on the phone.
class ZoneStore {
  static const _key = 'zone';

  /// Returns null on first launch (no zone chosen yet).
  static Future<String?> load() async =>
      (await SharedPreferences.getInstance()).getString(_key);

  static Future<void> save(String code) async =>
      (await SharedPreferences.getInstance()).setString(_key, code);
}
