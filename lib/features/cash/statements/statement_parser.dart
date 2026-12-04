/// Reads bank statement rows (from [pdfRows]) into transactions.
///
/// Works on the common Malaysian layout: one row per transaction that starts
/// with a date and ends with the amount and the balance after it, followed by
/// a few detail rows (who was paid, reference numbers). Tested on Maybank;
/// other banks follow the same shape and get their own tests as samples come.
library;

class StatementLine {
  final DateTime date;
  final String desc; // e.g. "IBK FUND TFR FR A/C"
  final List<String> details; // the rows under it
  final int amountSen; // + money in, - money out
  final int? balanceSen; // balance after this line, if printed
  StatementLine(
    this.date,
    this.desc,
    this.details,
    this.amountSen,
    this.balanceSen,
  );

  /// Who was paid or who paid, cleaned up ("Sri Delima Cafe").
  String get merchant => merchantOf(desc, details);

  /// Maybank MAE savings goals ("AUTO-DEDUCTION GOAL"): money kept, not spent.
  bool get isSavingsGoal =>
      details.any((d) => d.toUpperCase().contains('AUTO-DEDUCTION GOAL'));

  /// Stable id for this line, to remember what was done with it.
  String get key =>
      '${date.year}${date.month}${date.day}|$amountSen|${balanceSen ?? ''}|$desc';
}

class Statement {
  final String accountNo; // as printed, may be partly hidden
  final DateTime? date; // statement date
  final int? openingSen;
  final int? closingSen;
  final List<StatementLine> lines;
  final String bank; // "Maybank", "CIMB", "BSN"... or '' if not seen
  Statement(
    this.accountNo,
    this.date,
    this.openingSen,
    this.closingSen,
    this.lines, {
    this.bank = '',
  });

  DateTime? get from => lines.isEmpty ? null : lines.first.date;
  DateTime? get to => lines.isEmpty ? null : lines.last.date;

  /// True when every printed balance follows from the one before:
  /// proof that no line was misread.
  bool get balancesAddUp {
    var bal = openingSen;
    for (final l in lines) {
      if (bal != null) bal += l.amountSen;
      if (l.balanceSen != null) {
        if (bal != null && bal != l.balanceSen) return false;
        bal = l.balanceSen;
      }
    }
    return closingSen == null || bal == null || bal == closingSen;
  }
}

final _date = RegExp(
  r'^(\d{1,2})[/-](\d{1,2})[/-](\d{2,4})\b|^(\d{1,2}) ([A-Za-z]{3})(?: (\d{2,4}))?\b',
);
final _money = RegExp(
  r'(-?)((?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2})(?:\s?([+-]|CR|DR|Cr|Dr))?(?=\s|$)',
);
const _months = [
  'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', //
  'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC',
];

int _sen(RegExpMatch m) {
  final v = (double.parse(m.group(2)!.replaceAll(',', '')) * 100).round();
  final minus = m.group(1) == '-' || m.group(3) == '-';
  return minus ? -v : v;
}

/// +1 money in, -1 money out, 0 not printed.
int _sign(RegExpMatch m) => switch (m.group(3)?.toUpperCase()) {
  '+' || 'CR' => 1,
  '-' || 'DR' => -1,
  _ => 0,
};

DateTime? _parseDate(RegExpMatch m, int fallbackYear) {
  int year(String? y) {
    if (y == null) return fallbackYear;
    final n = int.parse(y);
    return n < 100 ? 2000 + n : n;
  }

  if (m.group(1) != null) {
    final d = int.parse(m.group(1)!), mo = int.parse(m.group(2)!);
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    return DateTime(year(m.group(3)), mo, d);
  }
  final mo = _months.indexOf(m.group(5)!.toUpperCase()) + 1;
  if (mo == 0) return null;
  return DateTime(year(m.group(6)), mo, int.parse(m.group(4)!));
}

bool _isBalanceRow(String upper, List<String> words) =>
    words.any(upper.contains);

Statement parseStatement(List<String> rows) {
  String accountNo = '';
  DateTime? stDate;
  int? opening, closing;
  final lines = <StatementLine>[];
  int? prevBal;
  var collecting = false; // detail rows go to the last line
  final fallbackYear = DateTime.now().year;

  for (final raw in rows) {
    final row = raw.trim();
    final upper = row.toUpperCase();

    final acc = RegExp(
      r'(?:ACCOUNT (?:NUMBER|NO)|NO\.? AKAUN|NOMBOR AKAUN)\.?\s*:?\s*([0-9][0-9 *xX-]{5,})',
    ).firstMatch(upper);
    if (acc != null && accountNo.isEmpty) accountNo = acc.group(1)!.trim();
    final sd = RegExp(
      r'(?:STATEMENT DATE|TARIKH PENYATA)\s*:?\s*(\d{1,2}/\d{1,2}/\d{2,4})',
    ).firstMatch(upper);
    if (sd != null) {
      stDate = _parseDate(_date.firstMatch(sd.group(1)!)!, fallbackYear);
    }

    final money = _money.allMatches(row).toList();
    if (_isBalanceRow(upper, const [
          'BEGINNING BALANCE', 'OPENING BALANCE', 'BALANCE B/F', //
          'BALANCE BROUGHT FORWARD', 'BAKI MULA', 'BAKI AWAL',
        ]) &&
        money.isNotEmpty) {
      opening = _sen(money.last);
      prevBal ??= opening;
      collecting = false;
      continue;
    }
    if (_isBalanceRow(upper, const [
      'ENDING BALANCE', 'CLOSING BALANCE', 'BALANCE C/F', 'BAKI AKHIR', //
      'TOTAL DEBIT', 'TOTAL CREDIT', 'JUMLAH',
    ])) {
      if (money.isNotEmpty &&
          !upper.contains('TOTAL') &&
          !upper.contains('JUMLAH')) {
        closing = _sen(money.last);
      }
      collecting = false;
      continue;
    }

    final dm = _date.firstMatch(row);
    final date = dm == null
        ? null
        : _parseDate(dm, stDate?.year ?? fallbackYear);
    if (date != null && money.isNotEmpty) {
      final balM = money.length >= 2 ? money.last : null;
      final amtM = money.length >= 2 ? money[money.length - 2] : money.last;
      final bal = balM == null ? null : _sen(balM);
      var amount = _sen(amtM).abs();
      // Direction: printed +/-, CR/DR; else from how the balance moved.
      var sign = _sign(amtM);
      if (sign == 0 && bal != null && prevBal != null) {
        sign = bal >= prevBal ? 1 : -1;
      }
      if (sign == 0) sign = -1;
      amount *= sign;
      final desc = row
          .substring(dm!.end, amtM.start)
          .trim()
          .replaceAll(RegExp(r'\s{2,}'), ' ');
      lines.add(StatementLine(date, desc, [], amount, bal));
      if (bal != null) prevBal = bal;
      collecting = true;
      continue;
    }

    // A detail row under the last transaction (no amounts, not a heading).
    if (collecting && money.isEmpty && lines.isNotEmpty) {
      final last = lines.last;
      if (last.details.length < 5 && !_looksLikeHeading(upper)) {
        last.details.add(row.replaceAll(RegExp(r'\s{2,}'), ' '));
      } else {
        collecting = false;
      }
    }
  }
  return Statement(
    accountNo,
    stDate,
    opening,
    closing,
    lines,
    bank: bankOf(rows),
  );
}

/// The bank's name, from the first rows of the statement.
String bankOf(List<String> rows) {
  final top = rows.take(15).join(' ').toUpperCase();
  for (final (k, name) in const [
    ('MAYBANK', 'Maybank'),
    ('CIMB', 'CIMB'),
    ('BSN', 'BSN'),
    ('BANK SIMPANAN', 'BSN'),
    ('RHB', 'RHB'),
    ('PUBLIC BANK', 'Public Bank'),
    ('BANK ISLAM', 'Bank Islam'),
    ('HONG LEONG', 'Hong Leong'),
    ('AMBANK', 'AmBank'),
    ('BANK RAKYAT', 'Bank Rakyat'),
    ('MANULIFE', 'Manulife'),
  ]) {
    if (top.contains(k)) return name;
  }
  return '';
}

bool _looksLikeHeading(String upper) => const [
  'PAGE', 'MUKA', 'STATEMENT', 'PENYATA', 'TRANSACTION DESCRIPTION', //
  'URUSNIAGA', 'ENTRY DATE', 'TARIKH', 'PROTECTED BY PIDM', 'BALANCE',
].any(upper.contains);

/// The likely merchant or person among the detail rows.
String merchantOf(String desc, List<String> details) {
  bool noise(String s) {
    final u = s.toUpperCase();
    return RegExp(r'^[\d\s*/.-]+$').hasMatch(s) ||
        RegExp(r'^(QR|REF|FPX|ID)\s?\d').hasMatch(u) ||
        const [
          'DUITNOW', 'FUND TRANSFER', 'AUTO-DEDUCTION', 'PAYMENT VIA', //
          'MBB CT', 'IBG', 'INTERBANK', 'TRANSFER FROM', 'TRANSFER TO',
        ].any(u.contains);
  }

  for (final d in details) {
    var s = d.replaceAll(RegExp(r'\s*\*+\s*$'), '').trim();
    if (s.isEmpty || noise(s)) continue;
    // "CYBERJAYA, MYS": a place, not a name.
    if (RegExp(r',\s*[A-Z]{3}$').hasMatch(s)) continue;
    return _tidy(s);
  }
  return _tidy(desc);
}

/// "JAYA GROCER DPULZE" -> "Jaya Grocer Dpulze"; mixed case stays.
String _tidy(String s) {
  if (s != s.toUpperCase()) return s;
  return s
      .toLowerCase()
      .split(' ')
      .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
      .join(' ');
}
