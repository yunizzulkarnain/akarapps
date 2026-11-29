import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../data/defaults.dart';
import '../models/cash_models.dart';
import 'cash_widget_sync.dart';

/// All AkarCash data, kept in memory and saved to one JSON file on the phone
/// (akarcash.json in the app's private folder).
///
/// Use [CashBook.open] to get the shared copy. Every change is saved right
/// away and the home screen widget is updated.
class CashBook {
  final File? _file; // null = memory only (tests)
  final List<CashAccount> _accounts;
  final List<CashCategory> _categories;
  final List<CashEntry> _entries;
  String? lastAccountId; // pre-selected account for the next entry

  CashBook._(
    this._file,
    this._accounts,
    this._categories,
    this._entries,
    this.lastAccountId,
  );

  /// Empty book with the default accounts and categories (used for tests
  /// and on first launch).
  factory CashBook.fresh({File? file}) =>
      CashBook._(file, defaultAccounts(), defaultCategories(), [], null);

  static CashBook? _shared;

  /// The shared book, loaded from disk on first use.
  static Future<CashBook> open() async {
    if (_shared != null) return _shared!;
    final dir = await getApplicationDocumentsDirectory();
    _shared = await loadFrom(File('${dir.path}/akarcash.json'));
    return _shared!;
  }

  /// Loads from [file]; a missing file gives a fresh book.
  static Future<CashBook> loadFrom(File file) async {
    if (!await file.exists()) {
      final book = CashBook.fresh(file: file);
      await book._save();
      return book;
    }
    final j = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    List<Map<String, dynamic>> list(String key) =>
        ((j[key] as List?) ?? const []).cast<Map<String, dynamic>>();
    return CashBook._(
      file,
      list('accounts').map(CashAccount.fromJson).toList(),
      list('categories').map(CashCategory.fromJson).toList(),
      list('entries').map(CashEntry.fromJson).toList(),
      j['lastAccount'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'lastAccount': lastAccountId,
    'accounts': [for (final a in _accounts) a.toJson()],
    'categories': [for (final c in _categories) c.toJson()],
    'entries': [for (final e in _entries) e.toJson()],
  };

  /// Writes to a temp file first, then swaps it in, so a crash while
  /// saving never leaves a half-written file.
  Future<void> _save() async {
    final file = _file;
    if (file == null) return;
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(toJson()), flush: true);
    await tmp.rename(file.path);
    await CashWidgetSync.push(this);
  }

  // ---- Reading (deleted items are hidden) ----

  List<CashAccount> get accounts =>
      _accounts.where((a) => !a.deleted).toList()
        ..sort((a, b) => a.order.compareTo(b.order));

  List<CashCategory> categories({required bool income}) =>
      _categories.where((c) => !c.deleted && c.isIncome == income).toList()
        ..sort((a, b) => a.order.compareTo(b.order));

  List<CashEntry> get entries => _entries.where((e) => !e.deleted).toList();

  /// Also finds deleted ones, so old entries still show their names.
  CashAccount? accountById(String? id) {
    for (final a in _accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  CashCategory? categoryById(String? id) {
    for (final c in _categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  // ---- Changing (add, or replace the item with the same id) ----

  Future<void> putEntry(CashEntry e) async {
    _replace(_entries, e, (x) => x.id);
    lastAccountId = e.accountId;
    await _save();
  }

  Future<void> deleteEntry(CashEntry e) => putEntry(e.markDeleted());

  Future<void> putAccount(CashAccount a) async {
    _replace(_accounts, a, (x) => x.id);
    await _save();
  }

  Future<void> putCategory(CashCategory c) async {
    _replace(_categories, c, (x) => x.id);
    await _save();
  }

  /// Adds imported data in one go (one save). Items with the same id are
  /// replaced. On a book with no entries yet, the starting accounts and
  /// categories that the import did not use are removed.
  Future<void> importAll({
    required List<CashAccount> accounts,
    required List<CashCategory> categories,
    required List<CashEntry> entries,
  }) async {
    final wasEmpty = this.entries.isEmpty;
    for (final a in accounts) {
      _replace(_accounts, a, (x) => x.id);
    }
    for (final c in categories) {
      _replace(_categories, c, (x) => x.id);
    }
    final byId = {for (var i = 0; i < _entries.length; i++) _entries[i].id: i};
    for (final e in entries) {
      final i = byId[e.id];
      if (i == null) {
        _entries.add(e);
      } else {
        _entries[i] = e;
      }
    }
    if (wasEmpty) {
      final usedAcc = {
        for (final e in _entries) ...[e.accountId, ?e.toAccountId],
      };
      final usedCat = {for (final e in _entries) e.categoryId};
      for (var i = 0; i < _accounts.length; i++) {
        if (!usedAcc.contains(_accounts[i].id)) {
          _accounts[i] = _accounts[i].copyWith(deleted: true);
        }
      }
      for (var i = 0; i < _categories.length; i++) {
        if (!usedCat.contains(_categories[i].id)) {
          _categories[i] = _categories[i].copyWith(deleted: true);
        }
      }
    }
    await _save();
  }

  static void _replace<T>(List<T> list, T item, String Function(T) id) {
    final i = list.indexWhere((x) => id(x) == id(item));
    if (i >= 0) {
      list[i] = item;
    } else {
      list.add(item);
    }
  }
}
