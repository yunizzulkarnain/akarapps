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
}
