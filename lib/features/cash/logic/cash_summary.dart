import '../models/cash_models.dart';

/// Totals worked out from entries. Pure functions (no saving), easy to test.
/// All lists passed in should already exclude deleted items.

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

bool sameMonth(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month;

/// Income and spending for a group of entries. Transfers are not counted:
/// moving money between your own accounts is not spending.
class Totals {
  final int incomeSen;
  final int expenseSen;
  const Totals(this.incomeSen, this.expenseSen);
  int get netSen => incomeSen - expenseSen;
}

Totals totalsOf(Iterable<CashEntry> entries) {
  var inc = 0, exp = 0;
  for (final e in entries) {
    if (e.isIncome) inc += e.amountSen;
    if (e.isExpense) exp += e.amountSen;
  }
  return Totals(inc, exp);
}

Iterable<CashEntry> inMonth(Iterable<CashEntry> all, DateTime month) =>
    all.where((e) => sameMonth(e.time, month));

Iterable<CashEntry> onDay(Iterable<CashEntry> all, DateTime day) =>
    all.where((e) => sameDay(e.time, day));

/// Entries grouped by day, newest day first; entries inside a day newest first.
List<MapEntry<DateTime, List<CashEntry>>> groupByDay(
  Iterable<CashEntry> entries,
) {
  final map = <DateTime, List<CashEntry>>{};
  for (final e in entries) {
    final d = DateTime(e.time.year, e.time.month, e.time.day);
    map.putIfAbsent(d, () => []).add(e);
  }
  final days = map.entries.toList()..sort((a, b) => b.key.compareTo(a.key));
  for (final d in days) {
    d.value.sort((a, b) => b.time.compareTo(a.time));
  }
  return days;
}

/// Current balance of an account: opening balance, plus income and
/// transfers in, minus spending and transfers out.
int balanceOf(CashAccount account, Iterable<CashEntry> all) {
  var sen = account.openingSen;
  for (final e in all) {
    if (e.accountId == account.id) {
      sen += e.isIncome ? e.amountSen : -e.amountSen;
    }
    if (e.isTransfer && e.toAccountId == account.id) sen += e.amountSen;
  }
  return sen;
}

/// The [count] spending categories used most in the last 30 days.
/// Ties go to the category listed first. Topped up with [fallback] ids.
List<String> topCategoryIds(
  Iterable<CashEntry> all,
  DateTime now, {
  int count = 3,
  List<String> fallback = const [],
}) {
  final since = now.subtract(const Duration(days: 30));
  final uses = <String, int>{};
  for (final e in all) {
    if (!e.isExpense || e.categoryId == null || e.time.isBefore(since)) {
      continue;
    }
    uses[e.categoryId!] = (uses[e.categoryId!] ?? 0) + 1;
  }
  final ranked = uses.keys.toList();
  // Stable sort: more uses first, otherwise keep the first-seen order.
  final pos = {for (var i = 0; i < ranked.length; i++) ranked[i]: i};
  ranked.sort((a, b) {
    final c = uses[b]!.compareTo(uses[a]!);
    return c != 0 ? c : pos[a]!.compareTo(pos[b]!);
  });
  for (final f in fallback) {
    if (!ranked.contains(f)) ranked.add(f);
  }
  return ranked.take(count).toList();
}

/// One line of an account's history: the entry, how it moved this account
/// (+ in, - out) and the balance right after it.
typedef LedgerLine = ({CashEntry entry, int signedSen, int balanceSen});

/// Every entry that touches [account] (spending, income, transfers in and
/// out), newest first, with the running balance after each one.
List<LedgerLine> accountLedger(CashAccount account, Iterable<CashEntry> all) {
  final list = [
    for (final e in all)
      if (!e.deleted &&
          (e.accountId == account.id || e.toAccountId == account.id))
        e,
  ]..sort((a, b) => a.time.compareTo(b.time));
  var bal = account.openingSen;
  final out = <LedgerLine>[];
  for (final e in list) {
    final signed = e.isTransfer
        ? (e.toAccountId == account.id ? e.amountSen : -e.amountSen)
        : (e.isIncome ? e.amountSen : -e.amountSen);
    bal += signed;
    out.add((entry: e, signedSen: signed, balanceSen: bal));
  }
  return out.reversed.toList();
}

/// Notes to offer while typing an entry's note, most used first.
/// Empty [typed]: the notes used before with this category › subcategory.
/// Otherwise: any note containing [typed] (same category first).
/// Looks at the last [months] months; each note once, newest spelling.
List<String> noteSuggestions(
  Iterable<CashEntry> all, {
  String? categoryId,
  String sub = '',
  String typed = '',
  DateTime? now,
  int months = 18,
  int limit = 6,
}) {
  final n = now ?? DateTime.now();
  final since = DateTime(n.year, n.month - months, n.day);
  final q = typed.trim().toLowerCase();
  final score = <String, double>{};
  final spelling = <String, (DateTime, String)>{};
  for (final e in all) {
    final note = e.note.trim();
    if (note.isEmpty || e.isTransfer || e.time.isBefore(since)) continue;
    final key = note.toLowerCase();
    if (note.startsWith('enc1:') || key == q) continue; // not unlocked / done
    final same = categoryId != null && e.categoryId == categoryId;
    final sameSub = same && e.sub == sub;
    if (q.isEmpty) {
      if (!same) continue;
    } else if (!key.contains(q)) {
      continue;
    }
    // Same subcategory counts most, then same category; starts-with first.
    var s = sameSub ? 3.0 : (same ? 2.0 : 1.0);
    if (q.isNotEmpty && key.startsWith(q)) s *= 2;
    score[key] = (score[key] ?? 0) + s;
    final prev = spelling[key];
    if (prev == null || e.time.isAfter(prev.$1)) spelling[key] = (e.time, note);
  }
  final keys = score.keys.toList()
    ..sort((a, b) => score[b]!.compareTo(score[a]!));
  return [for (final k in keys.take(limit)) spelling[k]!.$2];
}
