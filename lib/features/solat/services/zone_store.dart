import 'package:shared_preferences/shared_preferences.dart';

/// Saves the user's zone choice on the phone.
///
/// Two modes:
///  - auto: zone and town come from the phone's location (updated when the
///    app opens),
///  - manual: picked from the list; the place shown is the zone code.
class ZoneStore {
  static const _zoneKey = 'zone';
  static const _placeKey = 'zone_place';
  static const _autoKey = 'zone_auto';

  /// Returns null on first launch (no zone chosen yet).
  static Future<String?> load() async =>
      (await SharedPreferences.getInstance()).getString(_zoneKey);

  /// Town name to show (e.g. "Kajang"), or null if picked by hand.
  static Future<String?> loadPlace() async =>
      (await SharedPreferences.getInstance()).getString(_placeKey);

  /// True if the zone follows the phone's location.
  static Future<bool> isAuto() async =>
      (await SharedPreferences.getInstance()).getBool(_autoKey) ?? false;

  /// Zone picked from the list by hand.
  static Future<void> save(String code) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_zoneKey, code);
    await p.remove(_placeKey);
    await p.setBool(_autoKey, false);
  }

  /// Zone found from the phone's location.
  static Future<void> saveAuto(String code, String place) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_zoneKey, code);
    await p.setString(_placeKey, place);
    await p.setBool(_autoKey, true);
  }
}
