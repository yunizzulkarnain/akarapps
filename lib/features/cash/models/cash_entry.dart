/// One money record: a spending (most entries) or an income.
///
/// Money is kept in sen (whole numbers) so RM 12.50 is 1250.
/// This avoids rounding errors you get with doubles.
class CashEntry {
  final String id; // unique, made from the time it was created
  final int amountSen; // always positive; [isIncome] says the direction
  final String category; // id from data/categories.dart, e.g. "makan"
  final String note;
  final DateTime time; // when the money was spent or received
  final bool isIncome;

  const CashEntry({
    required this.id,
    required this.amountSen,
    required this.category,
    required this.time,
    this.note = '',
    this.isIncome = false,
  });

  /// Spending counts as minus, income as plus.
  int get signedSen => isIncome ? amountSen : -amountSen;

  CashEntry copyWith({
    int? amountSen,
    String? category,
    String? note,
    DateTime? time,
    bool? isIncome,
  }) => CashEntry(
    id: id,
    amountSen: amountSen ?? this.amountSen,
    category: category ?? this.category,
    note: note ?? this.note,
    time: time ?? this.time,
    isIncome: isIncome ?? this.isIncome,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'sen': amountSen,
    'cat': category,
    'note': note,
    'time': time.toIso8601String(),
    if (isIncome) 'in': true,
  };

  factory CashEntry.fromJson(Map<String, dynamic> j) => CashEntry(
    id: j['id'] as String,
    amountSen: j['sen'] as int,
    category: j['cat'] as String,
    note: (j['note'] as String?) ?? '',
    time: DateTime.parse(j['time'] as String),
    isIncome: (j['in'] as bool?) ?? false,
  );
}
