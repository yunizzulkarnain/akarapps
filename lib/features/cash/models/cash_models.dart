import 'dart:math';

/// AkarCash data: accounts, categories and entries.
///
/// Every item has an [id], an [updatedAt] time and a [deleted] flag.
/// Deleting only sets the flag, so a later cloud sync can tell other devices
/// "this was deleted". Money is in sen (RM 12.50 = 1250) to avoid rounding errors.

enum EntryType { expense, income, transfer }

/// A random id like "3f9a1c0b7d2e4a51". Safe to make offline, on any device.
String newCashId() {
  final r = Random.secure();
  return List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
}

int _now() => DateTime.now().millisecondsSinceEpoch;

/// Where money is kept: cash, a bank account, a savings tabung...
class CashAccount {
  final String id;
  final String name; // e.g. "CIMB SA"
  final String group; // heading on the accounts page, e.g. "Bank"
  final int openingSen; // balance before the first entry in AkarCash
  final int order;
  final int updatedAt;
  final bool deleted;

  CashAccount({
    String? id,
    required this.name,
    this.group = 'Bank',
    this.openingSen = 0,
    this.order = 0,
    int? updatedAt,
    this.deleted = false,
  }) : id = id ?? newCashId(),
       updatedAt = updatedAt ?? _now();

  /// A changed copy. The update time is set to now.
  CashAccount copyWith({
    String? name,
    String? group,
    int? openingSen,
    int? order,
    bool? deleted,
  }) => CashAccount(
    id: id,
    name: name ?? this.name,
    group: group ?? this.group,
    openingSen: openingSen ?? this.openingSen,
    order: order ?? this.order,
    deleted: deleted ?? this.deleted,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'group': group,
    'opening': openingSen,
    'order': order,
    'updated': updatedAt,
    if (deleted) 'deleted': true,
  };

  factory CashAccount.fromJson(Map<String, dynamic> j) => CashAccount(
    id: j['id'] as String,
    name: j['name'] as String,
    group: (j['group'] as String?) ?? 'Bank',
    openingSen: (j['opening'] as int?) ?? 0,
    order: (j['order'] as int?) ?? 0,
    updatedAt: (j['updated'] as int?) ?? 0,
    deleted: (j['deleted'] as bool?) ?? false,
  );
}

/// A spending or income type, with optional subcategories
/// (e.g. Makan -> Sarapan, Rarau, Malam).
class CashCategory {
  final String id;
  final String name;
  final bool isIncome;
  final String emoji; // shown in the app and on the home screen widget
  final List<String> subs;
  final int order;
  final int updatedAt;
  final bool deleted;

  CashCategory({
    String? id,
    required this.name,
    this.isIncome = false,
    this.emoji = '💸',
    this.subs = const [],
    this.order = 0,
    int? updatedAt,
    this.deleted = false,
  }) : id = id ?? newCashId(),
       updatedAt = updatedAt ?? _now();

  CashCategory copyWith({
    String? name,
    String? emoji,
    List<String>? subs,
    int? order,
    bool? deleted,
  }) => CashCategory(
    id: id,
    name: name ?? this.name,
    isIncome: isIncome,
    emoji: emoji ?? this.emoji,
    subs: subs ?? this.subs,
    order: order ?? this.order,
    deleted: deleted ?? this.deleted,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (isIncome) 'income': true,
    'emoji': emoji,
    'subs': subs,
    'order': order,
    'updated': updatedAt,
    if (deleted) 'deleted': true,
  };

  factory CashCategory.fromJson(Map<String, dynamic> j) => CashCategory(
    id: j['id'] as String,
    name: j['name'] as String,
    isIncome: (j['income'] as bool?) ?? false,
    emoji: (j['emoji'] as String?) ?? '💸',
    subs: ((j['subs'] as List?) ?? const []).cast<String>(),
    order: (j['order'] as int?) ?? 0,
    updatedAt: (j['updated'] as int?) ?? 0,
    deleted: (j['deleted'] as bool?) ?? false,
  );
}

/// One money record.
/// - expense: money out of [accountId], in [categoryId] / [sub].
/// - income: money into [accountId], in [categoryId] / [sub].
/// - transfer: money from [accountId] to [toAccountId] (no category).
class CashEntry {
  final String id;
  final EntryType type;
  final int amountSen; // always positive; [type] says the direction
  final String accountId;
  final String? toAccountId; // transfers only
  final String? categoryId; // not for transfers
  final String sub; // subcategory name, '' if none
  final String
  note; // short title, e.g. "aircond compressor" (encrypted when synced)
  final String description; // longer details (encrypted when synced)
  /// Receipt files (photos, PDF...) by file name, kept in the app's
  /// "receipts" folder. Cloud upload of the files themselves comes later.
  final List<String> files;
  final DateTime time;
  final int updatedAt;
  final bool deleted;

  CashEntry({
    String? id,
    required this.type,
    required this.amountSen,
    required this.accountId,
    this.toAccountId,
    this.categoryId,
    this.sub = '',
    this.note = '',
    this.description = '',
    this.files = const [],
    required this.time,
    int? updatedAt,
    this.deleted = false,
  }) : id = id ?? newCashId(),
       updatedAt = updatedAt ?? _now();

  bool get isExpense => type == EntryType.expense;
  bool get isIncome => type == EntryType.income;
  bool get isTransfer => type == EntryType.transfer;

  CashEntry markDeleted() => CashEntry(
    id: id,
    type: type,
    amountSen: amountSen,
    accountId: accountId,
    toAccountId: toAccountId,
    categoryId: categoryId,
    sub: sub,
    note: note,
    description: description,
    files: files,
    time: time,
    deleted: true,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'sen': amountSen,
    'acc': accountId,
    if (toAccountId != null) 'to': toAccountId,
    if (categoryId != null) 'cat': categoryId,
    if (sub.isNotEmpty) 'sub': sub,
    if (note.isNotEmpty) 'note': note,
    if (description.isNotEmpty) 'desc': description,
    if (files.isNotEmpty) 'files': files,
    'time': time.toIso8601String(),
    'updated': updatedAt,
    if (deleted) 'deleted': true,
  };

  factory CashEntry.fromJson(Map<String, dynamic> j) => CashEntry(
    id: j['id'] as String,
    type: EntryType.values.byName(j['type'] as String),
    amountSen: j['sen'] as int,
    accountId: j['acc'] as String,
    toAccountId: j['to'] as String?,
    categoryId: j['cat'] as String?,
    sub: (j['sub'] as String?) ?? '',
    note: (j['note'] as String?) ?? '',
    description: (j['desc'] as String?) ?? '',
    files: ((j['files'] as List?) ?? const []).cast<String>(),
    time: DateTime.parse(j['time'] as String),
    updatedAt: (j['updated'] as int?) ?? 0,
    deleted: (j['deleted'] as bool?) ?? false,
  );
}
