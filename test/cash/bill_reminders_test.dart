import 'package:akarapps/features/cash/logic/bill_reminders.dart';
import 'package:akarapps/features/cash/models/cash_models.dart';
import 'package:flutter_test/flutter_test.dart';

String tr(String en, String ms) => en;

void main() {
  final rumah = CashBill(
    id: 'r',
    name: 'Rumah',
    categoryId: 'bil',
    sub: 'Rumah',
    amountSen: 112155,
    dueDay: 1,
  );
  final tnb = CashBill(
    id: 't',
    name: 'TNB',
    categoryId: 'bil',
    sub: 'TNB',
    amountSen: 8210,
    dueDay: 1,
  );
  final ai = CashBill(
    id: 'a',
    name: 'AI',
    categoryId: 'bil',
    sub: 'AI',
    dueDay: 13,
  );
  CashEntry paid(DateTime t, String sub) => CashEntry(
    type: EntryType.expense,
    amountSen: 100,
    accountId: 'x',
    categoryId: 'bil',
    sub: sub,
    time: t,
  );

  test('day before, on the day and 2 days late; paid bills get none', () {
    final now = DateTime(2027, 1, 5, 12);
    final plan = planBillReminders(
      [rumah, tnb, ai],
      [paid(DateTime(2027, 1, 1), 'Rumah'), paid(DateTime(2027, 1, 1), 'TNB')],
      now,
    );
    final lines = [
      for (final r in plan)
        '${r.at.month}/${r.at.day} ${r.at.hour}h ${r.kind.name} '
            '${r.bills.map((b) => b.name).join('+')}',
    ];
    expect(lines, [
      '1/12 9h tomorrow AI',
      '1/13 9h today AI',
      '1/15 9h late AI',
      '1/31 9h tomorrow Rumah+TNB',
      '2/1 9h today Rumah+TNB',
      '2/3 9h late Rumah+TNB',
      '2/12 9h tomorrow AI',
      '2/13 9h today AI',
      '2/15 9h late AI',
    ]);
    // Ids are unique and above the prayer reminder range.
    expect(plan.map((r) => r.id).toSet().length, plan.length);
    expect(plan.every((r) => r.id >= billReminderIdBase), isTrue);
    final (title, body) = billReminderText(plan[4], tr);
    expect(title, 'Due today: 2 monthly payments');
    expect(body, 'Rumah, TNB · RM 1,203.65');
  });
}
