import '../models/cash_models.dart';
import 'cash_summary.dart';

/// Monthly bills: which are paid, due or overdue in a month, and which
/// repeating payments in the history look like bills. Pure functions.

enum BillState { paid, due, overdue, upcoming }

class BillStatus {
  final CashBill bill;
  final BillState state;
  final DateTime dueDate;
  final List<CashEntry> payments; // entries that pay it this month
  const BillStatus(this.bill, this.state, this.dueDate, this.payments);

  int get paidSen => payments.fold(0, (s, e) => s + e.amountSen);
}

/// The bill's due date in [month], e.g. day 31 in February = 28/29 Feb.
DateTime dueDateIn(CashBill bill, DateTime month) {
  final lastDay = DateTime(month.year, month.month + 1, 0).day;
  return DateTime(month.year, month.month, bill.dueDay.clamp(1, lastDay));
}

/// True when [e] pays [bill]: linked to it, or (for a bill with a
/// subcategory) an unlinked expense with the same category › subcategory.
bool paysBill(CashEntry e, CashBill bill) {
  if (e.isTransfer || e.isIncome) return false;
  if (e.billId != null) return e.billId == bill.id;
  return bill.sub.isNotEmpty &&
      e.categoryId == bill.categoryId &&
      e.sub == bill.sub;
}

/// Status of every bill in [month], judged at [now].
List<BillStatus> billsForMonth(
  List<CashBill> bills,
  Iterable<CashEntry> all,
  DateTime month,
  DateTime now,
) {
  final monthEntries = inMonth(all, month).toList();
  final today = DateTime(now.year, now.month, now.day);
  return [
    for (final b in bills)
      () {
        final payments = monthEntries.where((e) => paysBill(e, b)).toList()
          ..sort((x, y) => x.time.compareTo(y.time));
        final due = dueDateIn(b, month);
        final BillState state;
        if (payments.isNotEmpty) {
          state = BillState.paid;
        } else if (today.isAfter(due)) {
          state = BillState.overdue; // includes unpaid in past months
        } else if (sameMonth(month, now)) {
          state = BillState.due;
        } else {
          state = BillState.upcoming;
        }
        return BillStatus(b, state, due, payments);
      }(),
  ];
}

/// A repeating payment found in the history, offered as a new bill.
class BillSuggestion {
  final String categoryId;
  final String sub;
  final int typicalSen; // median amount
  final int typicalDay; // median day of the month
  final int months; // in how many of the checked months it appeared
  final String? accountId; // most used account
  const BillSuggestion(
    this.categoryId,
    this.sub,
    this.typicalSen,
    this.typicalDay,
    this.months,
    this.accountId,
  );
}

/// Expenses with the same category › subcategory in at least [minMonths]
/// of the [checkMonths] months before [now]'s month, about once a month,
/// and not yet a bill.
List<BillSuggestion> suggestBills(
  Iterable<CashEntry> all,
  List<CashBill> existing,
  DateTime now, {
  int checkMonths = 4,
  int minMonths = 3,
}) {
  final first = DateTime(now.year, now.month - checkMonths);
  final end = DateTime(now.year, now.month);
  final groups = <String, List<CashEntry>>{};
  for (final e in all) {
    if (!e.isExpense || e.categoryId == null || e.sub.isEmpty) continue;
    if (e.time.isBefore(first) || !e.time.isBefore(end)) continue;
    groups.putIfAbsent('${e.categoryId}\u0000${e.sub}', () => []).add(e);
  }
  int median(List<int> v) => (v..sort())[v.length ~/ 2];
  final out = <BillSuggestion>[];
  for (final g in groups.entries) {
    final list = g.value;
    final months = {for (final e in list) DateTime(e.time.year, e.time.month)};
    if (months.length < minMonths) continue;
    // A bill is paid about once a month; daily spending (Makan, Runcit)
    // shows up many times a month, so skip anything above 1.5 a month.
    if (list.length > months.length * 1.5) continue;
    final [cat, sub] = g.key.split('\u0000');
    if (existing.any((b) => b.categoryId == cat && b.sub == sub)) continue;
    final accounts = <String, int>{};
    for (final e in list) {
      accounts[e.accountId] = (accounts[e.accountId] ?? 0) + 1;
    }
    final topAccount =
        (accounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
            .first
            .key;
    out.add(
      BillSuggestion(
        cat,
        sub,
        median([for (final e in list) e.amountSen]),
        median([for (final e in list) e.time.day]),
        months.length,
        topAccount,
      ),
    );
  }
  out.sort((a, b) => a.typicalDay.compareTo(b.typicalDay));
  return out;
}

/// Total paid for all [bills] in each of the [count] months ending with
/// [month], oldest first. An entry that matches two bills counts once.
List<(DateTime, int)> billsHistory(
  List<CashBill> bills,
  Iterable<CashEntry> all,
  DateTime month, {
  int count = 6,
}) {
  final list = all.toList();
  return [
    for (var i = count - 1; i >= 0; i--)
      () {
        final m = DateTime(month.year, month.month - i);
        final paid = inMonth(
          list,
          m,
        ).where((e) => bills.any((b) => paysBill(e, b)));
        return (m, paid.fold(0, (s, e) => s + e.amountSen));
      }(),
  ];
}
