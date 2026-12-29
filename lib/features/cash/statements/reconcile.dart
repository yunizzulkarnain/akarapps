import '../models/cash_models.dart';
import 'statement_parser.dart';

enum LineState { matched, differs, missing }

class LineMatch {
  final StatementLine line;
  final LineState state;
  final CashEntry? entry; // the AkarCash entry (matched / differs)
  LineMatch(this.line, this.state, [this.entry]);
}

class Reconciliation {
  final List<LineMatch> lines;

  /// In AkarCash for this account and these dates, but not in the bank.
  final List<CashEntry> extra;
  Reconciliation(this.lines, this.extra);

  Iterable<LineMatch> of(LineState s) => lines.where((l) => l.state == s);
}

/// How an entry moves money on [accountId]: + in, - out, 0 not this account.
int signedOn(CashEntry e, String accountId) {
  if (e.deleted) return 0;
  if (e.type == EntryType.transfer) {
    if (e.accountId == accountId) return -e.amountSen;
    if (e.toAccountId == accountId) return e.amountSen;
    return 0;
  }
  if (e.accountId != accountId) return 0;
  return e.type == EntryType.income ? e.amountSen : -e.amountSen;
}

int _days(DateTime a, DateTime b) => DateTime(
  a.year,
  a.month,
  a.day,
).difference(DateTime(b.year, b.month, b.day)).inDays.abs();

/// Pairs each statement line with an AkarCash entry on [accountId]:
/// 1. matched: same amount and direction, within 3 days (closest first);
/// 2. differs: same direction, within 1 day, amount within 25% (or RM 5);
/// 3. missing: nothing close; offered to add.
Reconciliation reconcile(
  Statement st,
  Iterable<CashEntry> entries,
  String accountId,
) {
  if (st.lines.isEmpty) return Reconciliation([], []);
  final from = st.from!.subtract(const Duration(days: 3));
  final to = st.to!.add(const Duration(days: 4));
  final pool = [
    for (final e in entries)
      if (signedOn(e, accountId) != 0 &&
          !e.time.isBefore(from) &&
          e.time.isBefore(to))
        e,
  ];
  final used = <String>{};
  final result = List<LineMatch?>.filled(st.lines.length, null);

  CashEntry? best(StatementLine l, bool Function(CashEntry) ok) {
    CashEntry? pick;
    var pickScore = 1 << 30;
    for (final e in pool) {
      if (used.contains(e.id) || !ok(e)) continue;
      var score = _days(e.time, l.date) * 10;
      // Same merchant written in the note: a better pair.
      final m = l.merchant.toLowerCase();
      if (m.length > 2 && e.note.toLowerCase().contains(m.split(' ').first)) {
        score -= 5;
      }
      if (score < pickScore) {
        pick = e;
        pickScore = score;
      }
    }
    return pick;
  }

  // 1. Same amount: closest pairs first over the whole statement, so a
  // same-day match always wins (with several RM 50s in a week, going line
  // by line paired an entry with an earlier RM 50 and left its own line
  // "missing").
  final pairs = <(int, CashEntry, int)>[]; // (line, entry, score)
  for (var i = 0; i < st.lines.length; i++) {
    final l = st.lines[i];
    final m = l.merchant.toLowerCase();
    for (final e in pool) {
      if (signedOn(e, accountId) != l.amountSen) continue;
      final d = _days(e.time, l.date);
      if (d > 3) continue;
      var score = d * 10;
      if (m.length > 2 && e.note.toLowerCase().contains(m.split(' ').first)) {
        score -= 5;
      }
      pairs.add((i, e, score));
    }
  }
  pairs.sort((a, b) => a.$3.compareTo(b.$3));
  for (final (i, e, _) in pairs) {
    if (result[i] != null || used.contains(e.id)) continue;
    used.add(e.id);
    result[i] = LineMatch(st.lines[i], LineState.matched, e);
  }
  for (var i = 0; i < st.lines.length; i++) {
    if (result[i] != null) continue;
    final l = st.lines[i];
    final e = best(l, (e) {
      final s = signedOn(e, accountId);
      if (s.sign != l.amountSen.sign || _days(e.time, l.date) > 1) return false;
      final diff = (s - l.amountSen).abs();
      return diff <= 500 || diff <= l.amountSen.abs() * 0.25;
    });
    if (e != null) {
      used.add(e.id);
      result[i] = LineMatch(l, LineState.differs, e);
    } else {
      result[i] = LineMatch(l, LineState.missing);
    }
  }
  final extra = [
    for (final e in pool)
      if (!used.contains(e.id) &&
          !e.time.isBefore(st.from!) &&
          e.time.isBefore(st.to!.add(const Duration(days: 1))))
        e,
  ];
  return Reconciliation(result.cast<LineMatch>(), extra);
}

/// "barang dapur" + "Jaya Grocer" -> "barang dapur · Jaya Grocer".
String noteWithMerchant(String note, String merchant) {
  final n = note.trim();
  if (merchant.isEmpty) return n;
  if (n.isEmpty) return merchant;
  if (n.toLowerCase().contains(merchant.toLowerCase())) return n;
  return '$n · $merchant';
}

/// Category guess for a merchant: the one used most often with that name in
/// the note before. (category id, sub) or null.
(String, String)? guessCategory(String merchant, Iterable<CashEntry> entries) {
  final key = merchant.toLowerCase().split(' ').first;
  if (key.length < 3) return null;
  final counts = <(String, String), int>{};
  for (final e in entries) {
    if (e.deleted || e.categoryId == null) continue;
    if (!e.note.toLowerCase().contains(key)) continue;
    final k = (e.categoryId!, e.sub);
    counts[k] = (counts[k] ?? 0) + 1;
  }
  if (counts.isEmpty) return null;
  return counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
}

/// Bank balance against AkarCash's, at the start and the end of a
/// statement. A gap already there at the start came from an earlier month
/// (or a wrong opening balance); the change in the gap is this month's.
class BalanceGap {
  final int? bankStart, bankEnd; // null when the statement does not print it
  final int mineStart, mineEnd;
  BalanceGap(this.bankStart, this.bankEnd, this.mineStart, this.mineEnd);

  int? get startGap => bankStart == null ? null : bankStart! - mineStart;
  int? get endGap => bankEnd == null ? null : bankEnd! - mineEnd;

  /// What this statement's month added to the gap.
  int? get thisMonth =>
      startGap == null || endGap == null ? null : endGap! - startGap!;
}

BalanceGap balanceGap(
  Statement st,
  Iterable<CashEntry> entries,
  CashAccount account,
) {
  int mineBefore(DateTime t) {
    var bal = account.openingSen;
    for (final e in entries) {
      if (e.deleted || !e.time.isBefore(t)) continue;
      bal += signedOn(e, account.id);
    }
    return bal;
  }

  final from = st.from!, to = st.to!;
  final start = DateTime(from.year, from.month, from.day);
  final end = DateTime(to.year, to.month, to.day + 1); // end of last day
  final bankEnd =
      st.closingSen ??
      st.lines
          .lastWhere((l) => l.balanceSen != null, orElse: () => st.lines.last)
          .balanceSen;
  // Opening: printed, or worked back from the first line's balance.
  final first = st.lines.first;
  final bankStart =
      st.openingSen ??
      (first.balanceSen == null ? null : first.balanceSen! - first.amountSen);
  return BalanceGap(bankStart, bankEnd, mineBefore(start), mineBefore(end));
}
