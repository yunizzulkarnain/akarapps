import 'dart:convert';

import 'package:akarapps/features/cash/logic/bills.dart';
import 'package:akarapps/features/cash/models/cash_models.dart';
import 'package:akarapps/features/cash/services/cash_book.dart';
import 'package:flutter_test/flutter_test.dart';

CashEntry pay(
  DateTime t,
  String cat,
  String sub, {
  int sen = 10000,
  String? bill,
}) => CashEntry(
  type: EntryType.expense,
  amountSen: sen,
  accountId: 'a',
  categoryId: cat,
  sub: sub,
  billId: bill,
  time: t,
);

void main() {
  final tnb = CashBill(
    id: 'tnb',
    name: 'TNB',
    categoryId: 'bil',
    sub: 'TNB',
    dueDay: 15,
  );
  final loan = CashBill(
    id: 'loan',
    name: 'Car loan',
    categoryId: 'kereta',
    dueDay: 31, // no subcategory: only linked entries count
  );

  test('paid, due and overdue in the current month', () {
    final now = DateTime(2026, 12, 20);
    final entries = [pay(DateTime(2026, 12, 3), 'bil', 'TNB')];
    final s = billsForMonth([tnb, loan], entries, DateTime(2026, 12), now);
    expect(s[0].state, BillState.paid); // matched by category › sub
    expect(s[1].state, BillState.due); // due 31 Dec, still ahead
    expect(
      billsForMonth([tnb], [], DateTime(2026, 12), now).single.state,
      BillState.overdue, // due 15th, today 20th, nothing paid
    );
  });

  test('linked payment counts; other months and income do not', () {
    final now = DateTime(2026, 12, 2);
    final entries = [
      pay(DateTime(2026, 11, 28), 'kereta', 'Maybank', bill: 'loan'),
      pay(DateTime(2026, 12, 1), 'kereta', 'Maybank'), // not linked
    ];
    final nov = billsForMonth([loan], entries, DateTime(2026, 11), now);
    expect(nov.single.state, BillState.paid);
    final dec = billsForMonth([loan], entries, DateTime(2026, 12), now);
    expect(dec.single.state, BillState.due);
    // A past month left unpaid is overdue.
    final oct = billsForMonth([loan], entries, DateTime(2026, 10), now);
    expect(oct.single.state, BillState.overdue);
    // Future month.
    final jan = billsForMonth([loan], entries, DateTime(2027, 1), now);
    expect(jan.single.state, BillState.upcoming);
  });

  test('due day 31 falls on the last day of shorter months', () {
    expect(dueDateIn(loan, DateTime(2027, 2)), DateTime(2027, 2, 28));
    expect(dueDateIn(loan, DateTime(2028, 2)), DateTime(2028, 2, 29));
    expect(dueDateIn(loan, DateTime(2026, 12)), DateTime(2026, 12, 31));
  });

  test('suggestions: repeating payments in 3 of the last 4 months', () {
    final now = DateTime(2026, 12, 3);
    final entries = [
      for (final m in [8, 9, 10, 11])
        pay(DateTime(2026, m, 5), 'bil', 'Internet', sen: 12900),
      for (final m in [9, 11]) pay(DateTime(2026, m, 9), 'bil', 'Air'),
      for (final m in [8, 9, 10]) pay(DateTime(2026, m, 20), 'bil', 'TNB'),
      // Daily spending: many times a month, not a bill.
      for (final m in [8, 9, 10, 11])
        for (final d in [2, 9, 16, 23])
          pay(DateTime(2026, m, d), 'makan', 'Sarapan'),
    ];
    final s = suggestBills(entries, [tnb], now);
    expect(s.map((x) => x.sub), ['Internet']); // TNB is already a bill
    expect(s.single.typicalSen, 12900);
    expect(s.single.typicalDay, 5);
    expect(s.single.months, 4);
  });

  test('bills and bill links survive save/load and JSON', () {
    final e = pay(DateTime(2026, 12, 1), 'bil', 'TNB', bill: 'tnb');
    final back = CashEntry.fromJson(jsonDecode(jsonEncode(e.toJson())));
    expect(back.billId, 'tnb');
    final b = CashBill.fromJson(jsonDecode(jsonEncode(loan.toJson())));
    expect([b.name, b.dueDay, b.sub, b.amountSen], ['Car loan', 31, '', 0]);
  });

  test('bills sync like other items', () async {
    final book = CashBook.fresh()..pending.clear();
    await book.putBill(tnb);
    expect(book.pending, {'bill:tnb'});
    expect(book.pendingItems().single.$2['name'], 'TNB');
    final other = CashBook.fresh()..pending.clear();
    other.applyRemote([('bill', tnb.toJson())]);
    expect(other.bills.single.name, 'TNB');
  });

  test('6-month history adds up what was paid for bills each month', () {
    final all = [
      pay(DateTime(2027, 1, 1), 'bil', 'TNB', sen: 6120),
      pay(DateTime(2027, 1, 1), 'kereta', 'Maybank', sen: 43100, bill: 'loan'),
      pay(DateTime(2026, 12, 3), 'bil', 'TNB', sen: 7380),
      pay(DateTime(2026, 12, 9), 'bil', 'Other', sen: 999), // not a bill
      pay(DateTime(2026, 7, 1), 'bil', 'TNB'), // 7 months back: not shown
    ];
    final h = billsHistory([tnb, loan], all, DateTime(2027, 1));
    expect(h.length, 6);
    expect(h.first.$1, DateTime(2026, 8));
    expect(h.map((x) => x.$2), [0, 0, 0, 0, 7380, 49220]);
  });
}
