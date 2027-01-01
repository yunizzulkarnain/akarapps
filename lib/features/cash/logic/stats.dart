import '../models/cash_models.dart';
import 'cash_summary.dart';

/// Numbers for the Stats screen. Pure functions, easy to test.

enum StatsPeriod { week, month, year }

/// The period containing [anchor]: [start, end). Weeks start on Monday.
(DateTime, DateTime) periodRange(StatsPeriod p, DateTime anchor) {
  switch (p) {
    case StatsPeriod.week:
      final day = DateTime(anchor.year, anchor.month, anchor.day);
      final start = day.subtract(Duration(days: day.weekday - 1));
      return (start, DateTime(start.year, start.month, start.day + 7));
    case StatsPeriod.month:
      return (
        DateTime(anchor.year, anchor.month),
        DateTime(anchor.year, anchor.month + 1),
      );
    case StatsPeriod.year:
      return (DateTime(anchor.year), DateTime(anchor.year + 1));
  }
}

/// Moves [anchor] by [by] periods (negative = back).
DateTime shiftPeriod(StatsPeriod p, DateTime anchor, int by) => switch (p) {
  StatsPeriod.week => DateTime(anchor.year, anchor.month, anchor.day + 7 * by),
  StatsPeriod.month => DateTime(anchor.year, anchor.month + by),
  StatsPeriod.year => DateTime(anchor.year + by),
};

Iterable<CashEntry> inRange(
  Iterable<CashEntry> all,
  (DateTime, DateTime) range,
) => all.where((e) => !e.time.isBefore(range.$1) && e.time.isBefore(range.$2));

/// One slice of the chart: a category (or subcategory) and its total.
class Slice {
  final String key; // category id, or subcategory name
  final int sen;
  const Slice(this.key, this.sen);
}

/// Totals per category for income or expense, biggest first.
List<Slice> byCategory(Iterable<CashEntry> entries, {required bool income}) {
  final totals = <String, int>{};
  for (final e in entries) {
    if (e.isTransfer || e.isIncome != income || e.categoryId == null) continue;
    totals[e.categoryId!] = (totals[e.categoryId!] ?? 0) + e.amountSen;
  }
  return _sorted(totals);
}

/// Totals per subcategory inside one category ('' = no subcategory).
List<Slice> bySub(Iterable<CashEntry> entries, String categoryId) {
  final totals = <String, int>{};
  for (final e in entries) {
    if (e.categoryId != categoryId || e.isTransfer) continue;
    totals[e.sub] = (totals[e.sub] ?? 0) + e.amountSen;
  }
  return _sorted(totals);
}

List<Slice> _sorted(Map<String, int> totals) =>
    [for (final t in totals.entries) Slice(t.key, t.value)]
      ..sort((a, b) => b.sen.compareTo(a.sen));

/// Income and expense for the [count] months ending with [lastMonth],
/// oldest first.
List<(DateTime, Totals)> monthlyTrend(
  Iterable<CashEntry> all,
  DateTime lastMonth, {
  int count = 6,
}) => [
  for (var i = count - 1; i >= 0; i--)
    () {
      final m = DateTime(lastMonth.year, lastMonth.month - i);
      return (m, totalsOf(inMonth(all, m)));
    }(),
];

/// Whole-number percent of [part] in [whole], e.g. 34.
int percent(int part, int whole) =>
    whole == 0 ? 0 : (part * 100 / whole).round();

/// Totals of one category for the [count] periods ending with the one
/// containing [anchor], oldest first: ((start, end), sen).
List<((DateTime, DateTime), int)> categoryHistory(
  Iterable<CashEntry> all,
  String categoryId,
  StatsPeriod p,
  DateTime anchor, {
  int count = 6,
}) => [
  for (var i = count - 1; i >= 0; i--)
    () {
      final r = periodRange(p, shiftPeriod(p, anchor, -i));
      final sen = inRange(all, r)
          .where((e) => e.categoryId == categoryId && !e.isTransfer)
          .fold(0, (s, e) => s + e.amountSen);
      return (r, sen);
    }(),
];

/// The Insights screen in plain text for the AI chat: the period's totals,
/// each category against the period before, and the last 6 months.
/// Numbers and category names only (no notes, no account numbers).
String statsSummaryForAi({
  required Iterable<CashEntry> all,
  required StatsPeriod period,
  required DateTime anchor,
  required String label,
  required String Function(String id) categoryName,
}) {
  String rm(int sen) => (sen / 100).toStringAsFixed(2);
  final list = all.toList();
  final range = periodRange(period, anchor);
  final prevRange = periodRange(period, shiftPeriod(period, anchor, -1));
  final now = inRange(list, range).toList();
  final before = inRange(list, prevRange).toList();
  final t = totalsOf(now);
  final b = totalsOf(before);
  final out = StringBuffer()
    ..writeln('Looking at: ${period.name} $label')
    ..writeln(
      'Income RM ${rm(t.incomeSen)} (period before RM ${rm(b.incomeSen)})',
    )
    ..writeln(
      'Expense RM ${rm(t.expenseSen)} (period before RM ${rm(b.expenseSen)})',
    )
    ..writeln('Net RM ${rm(t.incomeSen - t.expenseSen)}');
  for (final income in [false, true]) {
    final slices = byCategory(now, income: income);
    final prev = {
      for (final s in byCategory(before, income: income)) s.key: s.sen,
    };
    if (slices.isEmpty) continue;
    out.writeln(income ? 'Income by category:' : 'Expense by category:');
    for (final s in slices.take(12)) {
      out.writeln(
        '- ${categoryName(s.key)}: RM ${rm(s.sen)}, period before '
        'RM ${rm(prev[s.key] ?? 0)}',
      );
    }
  }
  out.writeln('Last 6 months (income / expense):');
  for (final m in monthlyTrend(list, range.$1)) {
    out.writeln(
      '- ${m.$1.year}-${m.$1.month.toString().padLeft(2, '0')}: '
      'RM ${rm(m.$2.incomeSen)} / RM ${rm(m.$2.expenseSen)}',
    );
  }
  return out.toString();
}
