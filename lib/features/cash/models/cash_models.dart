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

/// One product on a receipt, e.g. from a Lotus shop: its barcode (if
/// scanned), name, how many, and the price for all of them.
class ShopItem {
  final String code; // barcode, '' when typed in without one
  final String name;
  final double qty;
  final int priceSen; // total for this line (qty x unit price)
  const ShopItem({
    this.code = '',
    required this.name,
    this.qty = 1,
    required this.priceSen,
  });

  int get unitSen => qty <= 0 ? priceSen : (priceSen / qty).round();

  Map<String, dynamic> toJson() => {
    if (code.isNotEmpty) 'c': code,
    'n': name,
    if (qty != 1) 'q': qty,
    'p': priceSen,
  };

  factory ShopItem.fromJson(Map<String, dynamic> j) => ShopItem(
    code: (j['c'] as String?) ?? '',
    name: (j['n'] as String?) ?? '',
    qty: (j['q'] as num?)?.toDouble() ?? 1,
    priceSen: (j['p'] as num?)?.toInt() ?? 0,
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

  /// Products bought (scanned barcodes or typed), for shops you track.
  final List<ShopItem> items;

  /// Set when this entry pays a monthly bill (see [CashBill]).
  final String? billId;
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
    this.items = const [],
    this.billId,
    required this.time,
    int? updatedAt,
    this.deleted = false,
  }) : id = id ?? newCashId(),
       updatedAt = updatedAt ?? _now();

  /// A changed copy with a new update time (so sync sends it).
  CashEntry edited({int? amountSen, String? note}) {
    final j = toJson()..['updated'] = _now();
    if (amountSen != null) j['sen'] = amountSen;
    if (note != null) j['note'] = note;
    return CashEntry.fromJson(j);
  }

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
    items: items,
    billId: billId,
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
    if (items.isNotEmpty) 'items': [for (final i in items) i.toJson()],
    if (billId != null) 'bill': billId,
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
    items: [
      for (final i in (j['items'] as List?) ?? const [])
        ShopItem.fromJson((i as Map).cast<String, dynamic>()),
    ],
    billId: j['bill'] as String?,
    time: DateTime.parse(j['time'] as String),
    updatedAt: (j['updated'] as int?) ?? 0,
    deleted: (j['deleted'] as bool?) ?? false,
  );
}

/// A bill paid every month (electricity, internet, car loan...).
/// A month counts it as paid when an entry in that month pays it: either
/// linked to it ([CashEntry.billId]) or, if the bill has a subcategory, an
/// expense with the same category and subcategory.
class CashBill {
  final String id;
  final String name; // e.g. "TNB"
  final String categoryId;
  final String sub; // '' = any subcategory (then only linked entries count)
  final int amountSen; // usual amount; 0 = varies
  final int dueDay; // 1..31 (31 = last day of shorter months)
  final String? accountId; // usual account to pay from
  final int order;
  final int updatedAt;
  final bool deleted;

  CashBill({
    String? id,
    required this.name,
    required this.categoryId,
    this.sub = '',
    this.amountSen = 0,
    this.dueDay = 1,
    this.accountId,
    this.order = 0,
    int? updatedAt,
    this.deleted = false,
  }) : id = id ?? newCashId(),
       updatedAt = updatedAt ?? _now();

  CashBill copyWith({
    String? name,
    String? categoryId,
    String? sub,
    int? amountSen,
    int? dueDay,
    String? accountId,
    int? order,
    bool? deleted,
  }) => CashBill(
    id: id,
    name: name ?? this.name,
    categoryId: categoryId ?? this.categoryId,
    sub: sub ?? this.sub,
    amountSen: amountSen ?? this.amountSen,
    dueDay: dueDay ?? this.dueDay,
    accountId: accountId ?? this.accountId,
    order: order ?? this.order,
    deleted: deleted ?? this.deleted,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'cat': categoryId,
    if (sub.isNotEmpty) 'sub': sub,
    'sen': amountSen,
    'due': dueDay,
    if (accountId != null) 'acc': accountId,
    'order': order,
    'updated': updatedAt,
    if (deleted) 'deleted': true,
  };

  factory CashBill.fromJson(Map<String, dynamic> j) => CashBill(
    id: j['id'] as String,
    name: j['name'] as String,
    categoryId: j['cat'] as String,
    sub: (j['sub'] as String?) ?? '',
    amountSen: (j['sen'] as int?) ?? 0,
    dueDay: (j['due'] as int?) ?? 1,
    accountId: j['acc'] as String?,
    order: (j['order'] as int?) ?? 0,
    updatedAt: (j['updated'] as int?) ?? 0,
    deleted: (j['deleted'] as bool?) ?? false,
  );
}
