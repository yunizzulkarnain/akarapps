import '../models/cash_entry.dart';

/// Totals worked out from a list of entries. Pure functions, easy to test.

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

bool sameMonth(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month;

/// Total spending (not income) on the day of [day].
int spentOnDay(List<CashEntry> all, DateTime day) => all
    .where((e) => !e.isIncome && sameDay(e.time, day))
    .fold(0, (sum, e) => sum + e.amountSen);

/// Total spending in the month of [month].
int spentInMonth(List<CashEntry> all, DateTime month) => all
    .where((e) => !e.isIncome && sameMonth(e.time, month))
    .fold(0, (sum, e) => sum + e.amountSen);

/// Total income in the month of [month].
int incomeInMonth(List<CashEntry> all, DateTime month) => all
    .where((e) => e.isIncome && sameMonth(e.time, month))
    .fold(0, (sum, e) => sum + e.amountSen);

/// Spending per category in a month, biggest first.
List<MapEntry<String, int>> spendingByCategory(
  List<CashEntry> all,
  DateTime month,
) {
  final totals = <String, int>{};
  for (final e in all) {
    if (e.isIncome || !sameMonth(e.time, month)) continue;
    totals[e.category] = (totals[e.category] ?? 0) + e.amountSen;
  }
  return totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
}

/// The [count] spending categories used most often in the last 30 days,
/// topped up from [fallback] when there is not enough history.
/// Used for the quick-add buttons on the widget.
List<String> topCategories(
  List<CashEntry> all,
  DateTime now, {
  int count = 3,
  List<String> fallback = const ['makan', 'minum', 'minyak'],
}) {
  final since = now.subtract(const Duration(days: 30));
  final uses = <String, int>{};
  for (final e in all) {
    if (e.isIncome || e.time.isBefore(since)) continue;
    uses[e.category] = (uses[e.category] ?? 0) + 1;
  }
  final ranked = uses.keys.toList()
    ..sort((a, b) => uses[b]!.compareTo(uses[a]!));
  for (final f in fallback) {
    if (!ranked.contains(f)) ranked.add(f);
  }
  return ranked.take(count).toList();
}
