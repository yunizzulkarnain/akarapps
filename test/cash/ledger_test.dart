import 'package:akarapps/features/cash/logic/cash_summary.dart';
import 'package:akarapps/features/cash/models/cash_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'account ledger: newest first, transfers both ways, running balance',
    () {
      final mbb = CashAccount(id: 'mbb', name: 'MBB', openingSen: 10000);
      final cash = CashAccount(id: 'cash', name: 'Cash');
      final list = [
        CashEntry(
          type: EntryType.expense,
          amountSen: 2500,
          accountId: 'mbb',
          categoryId: 'c',
          time: DateTime(2026, 12, 1),
        ),
        CashEntry(
          type: EntryType.income,
          amountSen: 100000,
          accountId: 'mbb',
          categoryId: 'c',
          time: DateTime(2026, 12, 3),
        ),
        CashEntry(
          type: EntryType.transfer,
          amountSen: 5000,
          accountId: 'mbb',
          toAccountId: 'cash',
          time: DateTime(2026, 12, 4),
        ),
        CashEntry(
          type: EntryType.transfer,
          amountSen: 700,
          accountId: 'cash',
          toAccountId: 'mbb',
          time: DateTime(2026, 12, 5),
        ),
        CashEntry(
          type: EntryType.expense,
          amountSen: 999,
          accountId: 'cash',
          categoryId: 'c',
          time: DateTime(2026, 12, 2),
        ),
        CashEntry(
          type: EntryType.expense,
          amountSen: 1,
          accountId: 'mbb',
          categoryId: 'c',
          time: DateTime(2026, 12, 6),
          deleted: true,
        ),
      ];
      final l = accountLedger(mbb, list);
      expect(l.map((x) => x.signedSen), [700, -5000, 100000, -2500]);
      expect(l.map((x) => x.balanceSen), [103200, 102500, 107500, 7500]);
      expect(l.first.balanceSen, balanceOf(mbb, list.where((e) => !e.deleted)));
      expect(accountLedger(cash, list).map((x) => x.signedSen), [
        -700,
        5000,
        -999,
      ]);
    },
  );

  test('note suggestions: this category first, then matches while typing', () {
    final now = DateTime(2027, 1, 1);
    CashEntry n(String note, String cat, {String sub = '', int daysAgo = 1}) =>
        CashEntry(
          type: EntryType.expense,
          amountSen: 100,
          accountId: 'a',
          categoryId: cat,
          sub: sub,
          note: note,
          time: now.subtract(Duration(days: daysAgo)),
        );
    final all = [
      n('Ngaji', 'belajar', sub: 'Kelas'),
      n('ngaji', 'belajar', sub: 'Kelas', daysAgo: 40),
      n('Ngaji', 'belajar', sub: 'Kelas', daysAgo: 70),
      n('Buku latihan', 'belajar', sub: 'Buku'),
      n('Nasi lemak', 'makan'),
      n('Nasi ayam', 'makan'),
      n('Nasi lemak', 'makan', daysAgo: 3),
      n('Old note', 'belajar', daysAgo: 900), // too old
      n('enc1:abcd', 'belajar'), // locked note
    ];
    expect(
      noteSuggestions(all, categoryId: 'belajar', sub: 'Kelas', now: now),
      ['Ngaji', 'Buku latihan'],
    );
    expect(noteSuggestions(all, typed: 'nasi', now: now), [
      'Nasi lemak',
      'Nasi ayam',
    ]);
    expect(noteSuggestions(all, typed: 'ngaji', now: now), isEmpty);
    expect(noteSuggestions(all, typed: 'nga', now: now), ['Ngaji']);
  });
}
