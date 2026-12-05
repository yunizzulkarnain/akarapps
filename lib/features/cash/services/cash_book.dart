import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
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

  // ---- Cloud sync state (see cloud/cash_sync.dart) ----
  /// Items changed on this phone and not yet sent, as "kind:id".
  final Set<String> pending;

  /// Receipt files waiting to be uploaded / deleted in the cloud.
  final Set<String> pendingUploads;
  final Set<String> pendingDeletes;

  /// Last change number received from the cloud.
  int syncSeq;

  /// When the last sync finished (ms), 0 = never.
  int lastSyncAt;

  /// Goes up after every save (local change or sync), so open screens can
  /// redraw themselves.
  final changes = ValueNotifier<int>(0);

  /// Called after every local change (used to start a sync soon).
  void Function()? onLocalChange;

  /// Monthly bills (see CashBill), deleted ones included.
  final List<CashBill> _bills;

  CashBook._(
    this._file,
    this._accounts,
    this._categories,
    this._entries,
    this.lastAccountId, {
    Set<String>? pending,
    Set<String>? pendingUploads,
    Set<String>? pendingDeletes,
    List<CashBill>? bills,
    this.syncSeq = 0,
    this.lastSyncAt = 0,
  }) : _bills = bills ?? [],
       pending = pending ?? {},
       pendingUploads = pendingUploads ?? {},
       pendingDeletes = pendingDeletes ?? {};

  /// Empty book with the default accounts and categories (used for tests
  /// and on first launch).
  factory CashBook.fresh({File? file}) {
    final book = CashBook._(
      file,
      defaultAccounts(),
      defaultCategories(),
      [],
      null,
    );
    // The starting accounts/categories also go to the cloud.
    for (final a in book._accounts) {
      book.pending.add('account:${a.id}');
    }
    for (final c in book._categories) {
      book.pending.add('category:${c.id}');
    }
    return book;
  }

  /// The one shared book. The *loading* is kept, not just the result:
  /// screens that open at the same moment (e.g. the list and the entry
  /// screen from the widget) must all get the same book. Keeping only the
  /// result let each caller load its own copy, so a new entry went into a
  /// copy the list was not showing.
  static Future<CashBook>? _shared;

  /// The shared book, loaded from disk on first use.
  /// On the web it starts empty and fills from the cloud (no defaults, so
  /// nothing extra is pushed); it is kept in memory only.
  static Future<CashBook> open() => _shared ??= _load();

  static Future<CashBook> _load() async {
    if (kIsWeb) return CashBook._(null, [], [], [], null);
    final dir = await getApplicationDocumentsDirectory();
    return loadFrom(File('${dir.path}/akarcash.json'));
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
      bills: list('bills').map(CashBill.fromJson).toList(),
      pending: ((j['pending'] as List?) ?? const []).cast<String>().toSet(),
      // Older saves had no upload list: upload every receipt once.
      pendingUploads: j.containsKey('pendingUploads')
          ? (j['pendingUploads'] as List).cast<String>().toSet()
          : {
              for (final e in list('entries'))
                ...((e['files'] as List?) ?? const []).cast<String>(),
            },
      pendingDeletes: ((j['pendingDeletes'] as List?) ?? const [])
          .cast<String>()
          .toSet(),
      syncSeq: (j['syncSeq'] as int?) ?? 0,
      lastSyncAt: (j['lastSyncAt'] as int?) ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'lastAccount': lastAccountId,
    'pending': pending.toList(),
    'pendingUploads': pendingUploads.toList(),
    'pendingDeletes': pendingDeletes.toList(),
    'syncSeq': syncSeq,
    'lastSyncAt': lastSyncAt,
    'accounts': [for (final a in _accounts) a.toJson()],
    'categories': [for (final c in _categories) c.toJson()],
    'bills': [for (final b in _bills) b.toJson()],
    'entries': [for (final e in _entries) e.toJson()],
  };

  /// Writes to a temp file first, then swaps it in, so a crash while
  /// saving never leaves a half-written file.
  /// Saves without telling the sync (used by the sync itself).
  Future<void> saveSynced() => _save();

  Future<void> _changed(String key) async {
    pending.add(key);
    await _save();
    onLocalChange?.call();
  }

  /// Saves run one after another. Two at once (e.g. a receipt added while
  /// sync saves) both wrote the same .tmp file; the first rename took it
  /// and the second failed ("Cannot rename ... .tmp", seen in a crash
  /// report). Each save in the queue writes the book as it is then.
  Future<void> _saving = Future.value();

  Future<void> _save() {
    final next = _saving.then((_) => _write(), onError: (_) => _write());
    _saving = next.then<void>((_) {}, onError: (_) {});
    return next;
  }

  Future<void> _write() async {
    final file = _file;
    if (file == null) {
      changes.value++;
      return;
    }
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(toJson()), flush: true);
    await tmp.rename(file.path);
    changes.value++;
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
    await _changed('entry:${e.id}');
  }

  Future<void> deleteEntry(CashEntry e) => putEntry(e.markDeleted());

  Future<void> putAccount(CashAccount a) async {
    _replace(_accounts, a, (x) => x.id);
    await _changed('account:${a.id}');
  }

  Future<void> putCategory(CashCategory c) async {
    _replace(_categories, c, (x) => x.id);
    await _changed('category:${c.id}');
  }

  /// Live bills, by due day then order.
  List<CashBill> get bills => _bills.where((b) => !b.deleted).toList()
    ..sort(
      (a, b) => a.dueDay != b.dueDay
          ? a.dueDay.compareTo(b.dueDay)
          : a.order.compareTo(b.order),
    );

  CashBill? billById(String? id) {
    for (final b in _bills) {
      if (b.id == id) return b;
    }
    return null;
  }

  Future<void> putBill(CashBill b) async {
    _replace(_bills, b, (x) => x.id);
    await _changed('bill:${b.id}');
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
    // Everything imported (and anything marked deleted) goes to the cloud.
    pending
      ..addAll([for (final a in _accounts) 'account:${a.id}'])
      ..addAll([for (final c in _categories) 'category:${c.id}'])
      ..addAll([for (final e in entries) 'entry:${e.id}']);
    await _save();
    onLocalChange?.call();
  }

  // ---- Sync helpers ----

  /// A receipt was added on this device: upload it at the next sync.
  void markFileUpload(String name) {
    pendingDeletes.remove(name);
    pendingUploads.add(name);
  }

  /// A receipt was removed: delete the cloud copy at the next sync.
  void markFileDelete(String name) {
    pendingUploads.remove(name);
    pendingDeletes.add(name);
  }

  /// Every receipt of every live entry (e.g. to re-upload after a new key).
  List<String> get allFiles => [for (final e in entries) ...e.files];

  /// After a notes password change: every entry with text is sent again,
  /// encrypted with the new key.
  void markTextForResend() {
    for (final e in _entries) {
      if (e.note.isNotEmpty || e.description.isNotEmpty) {
        pending.add('entry:${e.id}');
      }
    }
  }

  /// Every pending item as (key, JSON). Deleted items are included
  /// (with "deleted": true) so the cloud learns about the delete.
  List<(String, Map<String, dynamic>)> pendingItems() {
    final byKey = <String, Map<String, dynamic>>{
      for (final a in _accounts) 'account:${a.id}': a.toJson(),
      for (final c in _categories) 'category:${c.id}': c.toJson(),
      for (final e in _entries) 'entry:${e.id}': e.toJson(),
      for (final b in _bills) 'bill:${b.id}': b.toJson(),
    };
    return [
      for (final k in pending)
        if (byKey[k] case final json?) (k, json),
    ];
  }

  /// Takes items from the cloud where they are newer than ours.
  /// Each item is (kind, JSON). Does not save and does not mark pending.
  void applyRemote(List<(String, Map<String, dynamic>)> items) {
    final entryIndex = {
      for (var i = 0; i < _entries.length; i++) _entries[i].id: i,
    };
    for (final (kind, json) in items) {
      final updated = (json['updated'] as int?) ?? 0;
      switch (kind) {
        case 'account':
          final a = CashAccount.fromJson(json);
          final old = accountById(a.id);
          if (old == null || updated > old.updatedAt) {
            _replace(_accounts, a, (x) => x.id);
            pending.remove('account:${a.id}');
          }
        case 'category':
          final c = CashCategory.fromJson(json);
          final old = categoryById(c.id);
          if (old == null || updated > old.updatedAt) {
            _replace(_categories, c, (x) => x.id);
            pending.remove('category:${c.id}');
          }
        case 'bill':
          final b = CashBill.fromJson(json);
          final old = billById(b.id);
          if (old == null || updated > old.updatedAt) {
            _replace(_bills, b, (x) => x.id);
            pending.remove('bill:${b.id}');
          }
        case 'entry':
          final e = CashEntry.fromJson(json);
          final i = entryIndex[e.id];
          if (i == null) {
            entryIndex[e.id] = _entries.length;
            _entries.add(e);
          } else if (updated > _entries[i].updatedAt) {
            _entries[i] = e;
            pending.remove('entry:${e.id}');
          }
      }
    }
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
