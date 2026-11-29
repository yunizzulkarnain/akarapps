import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/cash_entry.dart';

/// Saves AkarCash entries on the phone (shared_preferences, as one JSON list).
///
/// Fine for a personal budget: a few thousand entries is only a few hundred KB.
/// Note: data is lost if the app is uninstalled (no cloud backup yet).
class CashStore {
  static const _entriesKey = 'cash_entries';
  static const _budgetKey = 'cash_budget_sen';

  /// All entries, newest first.
  static Future<List<CashEntry>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_entriesKey);
    if (raw == null) return [];
    try {
      final list = (jsonDecode(raw) as List)
          .map((j) => CashEntry.fromJson(j as Map<String, dynamic>))
          .toList();
      list.sort((a, b) => b.time.compareTo(a.time));
      return list;
    } catch (_) {
      return []; // broken data should never crash the app
    }
  }

  static Future<void> _save(List<CashEntry> all) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _entriesKey,
      jsonEncode([for (final e in all) e.toJson()]),
    );
  }

  /// Adds a new entry, or replaces the one with the same id (edit).
  static Future<List<CashEntry>> put(CashEntry entry) async {
    final all = await load();
    all.removeWhere((e) => e.id == entry.id);
    all.add(entry);
    all.sort((a, b) => b.time.compareTo(a.time));
    await _save(all);
    return all;
  }

  static Future<List<CashEntry>> delete(String id) async {
    final all = await load();
    all.removeWhere((e) => e.id == id);
    await _save(all);
    return all;
  }

  /// Monthly spending budget in sen, or null when not set.
  static Future<int?> loadBudget() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_budgetKey);
  }

  static Future<void> saveBudget(int? sen) async {
    final prefs = await SharedPreferences.getInstance();
    if (sen == null) {
      await prefs.remove(_budgetKey);
    } else {
      await prefs.setInt(_budgetKey, sen);
    }
  }

  /// A new unique id for an entry.
  static String newId() => DateTime.now().microsecondsSinceEpoch.toString();
}
