import '../models/cash_models.dart';
import 'bills.dart';
import 'money.dart';

/// When a reminder is about a bill: the day before, on the day, or still
/// not paid 2 days after.
enum BillReminderKind { tomorrow, today, late }

/// One planned bill notification (pure data, so it can be unit tested).
/// Bills due on the same day share one notification.
class BillReminder {
  final int id;
  final DateTime at;
  final BillReminderKind kind;
  final List<CashBill> bills;
  const BillReminder(this.id, this.at, this.kind, this.bills);

  int get totalSen => bills.fold(0, (s, b) => s + b.amountSen);
}

/// Notification ids from here up are bill reminders; prayer reminders use
/// 9-digit dates (2027010100..) below it.
const billReminderIdBase = 900000000;

/// Reminders for unpaid bills in this month and next, from [now], at [hour]
/// o'clock: the day before the due day, on the due day, and 2 days after if
/// still unpaid. A bill paid already this month gets none.
List<BillReminder> planBillReminders(
  List<CashBill> bills,
  Iterable<CashEntry> all,
  DateTime now, {
  int hour = 9,
}) {
  final groups = <(DateTime, BillReminderKind), List<CashBill>>{};
  for (final month in [
    DateTime(now.year, now.month),
    DateTime(now.year, now.month + 1),
  ]) {
    for (final s in billsForMonth(bills, all, month, now)) {
      if (s.state == BillState.paid) continue;
      final due = s.dueDate;
      for (final (day, kind) in [
        (due.subtract(const Duration(days: 1)), BillReminderKind.tomorrow),
        (due, BillReminderKind.today),
        (due.add(const Duration(days: 2)), BillReminderKind.late),
      ]) {
        final at = DateTime(day.year, day.month, day.day, hour);
        if (!at.isAfter(now)) continue;
        groups.putIfAbsent((at, kind), () => []).add(s.bill);
      }
    }
  }
  final out = [
    for (final g in groups.entries)
      BillReminder(
        billReminderIdBase +
            ((g.key.$1.year % 100) * 10000 +
                    g.key.$1.month * 100 +
                    g.key.$1.day) *
                10 +
            g.key.$2.index,
        g.key.$1,
        g.key.$2,
        g.value,
      ),
  ]..sort((a, b) => a.at.compareTo(b.at));
  return out;
}

/// "Rumah, TNB and 2 more" style list of names.
String billNames(List<CashBill> bills) {
  final names = bills.map((b) => b.name).toList();
  if (names.length <= 3) return names.join(', ');
  return '${names.take(3).join(', ')} +${names.length - 3}';
}

/// Notification text for [r]: (title, body). Amounts only as a total.
(String, String) billReminderText(
  BillReminder r,
  String Function(String en, String ms) tr,
) {
  final n = r.bills.length;
  final what = n == 1
      ? r.bills.first.name
      : tr('$n monthly payments', '$n bayaran bulanan');
  final title = switch (r.kind) {
    BillReminderKind.tomorrow => tr('Due tomorrow: $what', 'Esok: $what'),
    BillReminderKind.today => tr('Due today: $what', 'Hari ini: $what'),
    BillReminderKind.late => tr('Not paid yet: $what', 'Belum dibayar: $what'),
  };
  final total = r.totalSen > 0 ? ' · ${formatRm(r.totalSen)}' : '';
  return (title, '${billNames(r.bills)}$total');
}
