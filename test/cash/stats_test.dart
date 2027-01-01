import 'package:akarapps/features/cash/logic/stats.dart';
import 'package:akarapps/features/cash/models/cash_models.dart';
import 'package:flutter_test/flutter_test.dart';

CashEntry e(
  int sen,
  DateTime t,
  String cat, {
  String sub = '',
  bool income = false,
}) => CashEntry(
  type: income ? EntryType.income : EntryType.expense,
  amountSen: sen,
  accountId: 'a',
  categoryId: cat,
  sub: sub,
  time: t,
);

void main() {
  test('period ranges: week starts Monday, month and year', () {
    final sun = DateTime(2026, 11, 29, 20);
    expect(periodRange(StatsPeriod.week, sun), (
      DateTime(2026, 11, 23),
      DateTime(2026, 11, 30),
    ));
    expect(periodRange(StatsPeriod.month, sun), (
      DateTime(2026, 11),
      DateTime(2026, 12),
    ));
    expect(periodRange(StatsPeriod.year, sun), (
      DateTime(2026),
      DateTime(2027),
    ));
    expect(
      shiftPeriod(StatsPeriod.month, DateTime(2026, 1), -1),
      DateTime(2025, 12),
    );
  });

  test('category and subcategory totals, biggest first', () {
    final t = DateTime(2026, 11, 10);
    final list = [
      e(3050, t, 'makan', sub: 'Rarau'),
      e(4150, t, 'makan', sub: 'Sarapan'),
      e(15360, t, 'runcit'),
      e(500000, t, 'gaji', income: true),
      e(999, DateTime(2026, 12, 1), 'makan'), // next month
    ];
    final nov = inRange(list, periodRange(StatsPeriod.month, t)).toList();
    final out = byCategory(nov, income: false);
    expect(out.map((s) => s.key), ['runcit', 'makan']);
    expect(out.last.sen, 7200);
    expect(byCategory(nov, income: true).single.sen, 500000);
    expect(bySub(nov, 'makan').map((s) => s.key), ['Sarapan', 'Rarau']);
    expect(percent(7200, 22560), 32);
    expect(percent(1, 0), 0);
  });

  test('6-month trend ends with the given month', () {
    final list = [
      e(100, DateTime(2026, 6, 5), 'x'),
      e(200, DateTime(2026, 11, 5), 'x'),
    ];
    final m = monthlyTrend(list, DateTime(2026, 11));
    expect(m.length, 6);
    expect(m.first.$1, DateTime(2026, 6));
    expect(m.first.$2.expenseSen, 100);
    expect(m.last.$2.expenseSen, 200);
  });

  test('category history: last 6 months of one category, oldest first', () {
    CashEntry e(int sen, DateTime t, String cat) => CashEntry(
      type: EntryType.expense,
      amountSen: sen,
      accountId: 'a',
      categoryId: cat,
      time: t,
    );
    final all = [
      e(112155, DateTime(2027, 1, 1), 'bil'),
      e(18120, DateTime(2027, 1, 3), 'bil'),
      e(112155, DateTime(2026, 12, 3), 'bil'),
      e(16015, DateTime(2026, 12, 3), 'bil'),
      e(999, DateTime(2026, 12, 5), 'makan'),
      e(112155, DateTime(2026, 7, 1), 'bil'), // 7th month back: not shown
    ];
    final h = categoryHistory(
      all,
      'bil',
      StatsPeriod.month,
      DateTime(2027, 1, 15),
    );
    expect(h.length, 6);
    expect(h.first.$1.$1, DateTime(2026, 8));
    expect(h.last.$1.$1, DateTime(2027, 1));
    expect(h.map((x) => x.$2), [0, 0, 0, 0, 128170, 130275]);
  });

  test('AI summary of a month: totals, categories vs before, 6 months', () {
    CashEntry e(int sen, DateTime t, String cat, {bool income = false}) =>
        CashEntry(
          type: income ? EntryType.income : EntryType.expense,
          amountSen: sen,
          accountId: 'a',
          categoryId: cat,
          time: t,
        );
    final all = [
      e(500000, DateTime(2027, 1, 1), 'gaji', income: true),
      e(112155, DateTime(2027, 1, 1), 'bil'),
      e(20000, DateTime(2027, 1, 2), 'makan'),
      e(112155, DateTime(2026, 12, 3), 'bil'),
    ];
    final text = statsSummaryForAi(
      all: all,
      period: StatsPeriod.month,
      anchor: DateTime(2027, 1, 15),
      label: 'Jan 2027',
      categoryName: (id) => id.toUpperCase(),
    );
    expect(text, contains('Looking at: month Jan 2027'));
    expect(text, contains('Income RM 5000.00 (period before RM 0.00)'));
    expect(text, contains('Expense RM 1321.55 (period before RM 1121.55)'));
    expect(text, contains('- BIL: RM 1121.55, period before RM 1121.55'));
    expect(text, contains('- MAKAN: RM 200.00, period before RM 0.00'));
    expect(text, contains('- 2027-01: RM 5000.00 / RM 1321.55'));
  });
}
