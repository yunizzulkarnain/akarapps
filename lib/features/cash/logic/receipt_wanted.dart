import '../models/cash_models.dart';

/// Receipts you want kept, e.g. every Lotus's shop, so the items can be
/// looked at later. Pure functions, easy to test.

/// Words from a comma list: "lotus, tesco" -> ['lotus', 'tesco'].
List<String> receiptWords(String text) => [
  for (final w in text.split(','))
    if (w.trim().isNotEmpty) w.trim().toLowerCase(),
];

/// True when [e] is an expense whose note, description or subcategory
/// mentions one of [words] (e.g. Runcit › Lotus's), and it has no receipt
/// attached yet.
bool wantsReceipt(CashEntry e, List<String> words) {
  if (!e.isExpense || e.files.isNotEmpty || words.isEmpty) return false;
  final text = '${e.note} ${e.description} ${e.sub}'.toLowerCase();
  return words.any(text.contains);
}

/// Entries to remind about now: wanting a receipt, dated in the last
/// [days] days (so old ones don't all fire at once), not reminded before.
List<CashEntry> receiptsToRemind(
  Iterable<CashEntry> all,
  List<String> words,
  Set<String> alreadyReminded,
  DateTime now, {
  int days = 3,
}) {
  final since = now.subtract(Duration(days: days));
  return [
    for (final e in all)
      if (!alreadyReminded.contains(e.id) &&
          e.time.isAfter(since) &&
          wantsReceipt(e, words))
        e,
  ];
}
