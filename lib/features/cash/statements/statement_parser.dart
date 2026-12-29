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
  // 02/10/26, 2-10-2026, "29 Dec 2026", "02OCT" (BSN: no space, no year).
  r'^(\d{1,2})[/-](\d{1,2})[/-](\d{2,4})\b|^(\d{1,2}) ?([A-Za-z]{3})(?: (\d{2,4}))?(?![A-Za-z])',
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

Statement parseStatement(List<String> input) {
  // "MYR 15. 60" (CIMB Clicks) -> "15.60".
  final rows = [
    for (final r in input)
      r
          .replaceAllMapped(
            RegExp(r'(\d)\.\s+(\d{2})(?!\d)'),
            (m) => '${m[1]}.${m[2]}',
          )
          .replaceAll(RegExp(r'\b(?:MYR|RM)\s*(?=-?\d)'), ''),
  ];
  String accountNo = '';
  DateTime? stDate;
  int? opening, closing;
  final raw = <_RawLine>[];
  var collecting = false; // detail rows go to the last line
  var pre = <String>[]; // rows above a transaction in its own cell
  final fallbackYear = DateTime.now().year;

  for (final r in rows) {
    final row = r.trim();
    // A blank row is the edge of a table cell (see pdfRows).
    if (row.isEmpty) {
      collecting = false;
      pre = [];
      continue;
    }
    final upper = row.toUpperCase();

    final acc = RegExp(
      r'(?:ACCOUNT (?:NUMBER|NO)|NO\.? AKAUN|NOMBOR AKAUN)\.?\s*:?\s*([0-9][0-9 *xX-]{5,})',
    ).firstMatch(upper);
    if (acc != null && accountNo.isEmpty) accountNo = acc.group(1)!.trim();
    // Maybank: the label can come out jumbled with its Chinese heading
    // ("AC戶CO號UNT : 168603-…"); the number's shape gives it away.
    if (accountNo.isEmpty && raw.isEmpty) {
      final mbb = RegExp(r':\s*(\d{6}-\d{6})\b').firstMatch(row);
      if (mbb != null) accountNo = mbb.group(1)!;
    }
    // CIMB Clicks: the number alone under the account name, "70 1234567 8".
    if (accountNo.isEmpty && raw.isEmpty) {
      final bare = RegExp(r'^(\d{2} \d{7} \d)\b').firstMatch(row);
      if (bare != null) accountNo = bare.group(1)!;
    }
    final sd = RegExp(
      r'(?:STATEMENT DATE|TARIKH PENYATA)\s*:?\s*(\d{1,2}/\d{1,2}/\d{2,4})',
    ).firstMatch(upper);
    if (sd != null) {
      stDate = _parseDate(_date.firstMatch(sd.group(1)!)!, fallbackYear);
    }

    final money = _money.allMatches(row).toList();
    if (_isBalanceRow(upper, const [
          'BEGINNING BALANCE', 'OPENING BALANCE', 'BALANCE B/F', //
          'BALANCE BROUGHT FORWARD', 'BAKI MULA', 'BAKI AWAL', 'BAKI HADAPAN',
        ]) &&
        money.isNotEmpty) {
      opening = _sen(money.last);
      collecting = false;
      pre = [];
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
      pre = [];
      continue;
    }

    final dm = _date.firstMatch(row);
    final date = dm == null
        ? null
        : _parseDate(dm, stDate?.year ?? fallbackYear);
    if (date != null && money.isNotEmpty) {
      final balM = money.length >= 2 ? money.last : null;
      final amtM = money.length >= 2 ? money[money.length - 2] : money.last;
      final desc = row
          .substring(dm!.end, amtM.start)
          .trim()
          .replaceAll(RegExp(r'\s{2,}'), ' ');
      raw.add(
        _RawLine(
          date,
          desc,
          // Rows above it in the same cell come first (CIMB Clicks puts
          // the date in the middle of the cell).
          [...pre, if (pre.isNotEmpty) desc],
          _sen(amtM).abs(),
          _sign(amtM),
          balM == null ? null : _sen(balM),
        ),
      );
      pre = [];
      collecting = true;
      continue;
    }

    if (money.isNotEmpty || _looksLikeHeading(upper)) continue;
    // Maybank's headings repeat in Chinese on every page.
    if (RegExp(r'[\u4e00-\u9fff]').hasMatch(row)) continue;
    final clean = row.replaceAll(RegExp(r'\s{2,}'), ' ');
    if (collecting && raw.isNotEmpty && raw.last.details.length < 8) {
      raw.last.details.add(clean); // a detail row under the last one
    } else if (pre.length < 6) {
      pre.add(clean); // may belong to the next one, in the same cell
    }
  }

  // No year printed (BSN "02DEC" on a January statement): a date after
  // the statement date is from the year before.
  if (stDate != null) {
    for (var i = 0; i < raw.length; i++) {
      final d = raw[i].date;
      if (d.isAfter(stDate.add(const Duration(days: 1)))) {
        raw[i] = _RawLine(
          DateTime(d.year - 1, d.month, d.day),
          raw[i].desc,
          raw[i].details,
          raw[i].amount,
          raw[i].sign,
          raw[i].balance,
        );
      }
    }
  }
  // Newest first (CIMB Clicks): put in date order.
  if (raw.length > 1 && raw.first.date.isAfter(raw.last.date)) {
    final r = raw.reversed.toList();
    raw
      ..clear()
      ..addAll(r);
  }
  // Direction: printed +/-, CR/DR; else from how the balance moved;
  // else from the words (the first line of a list without an opening).
  final lines = <StatementLine>[];
  int? prevBal = opening;
  for (final l in raw) {
    var sign = l.sign;
    if (sign == 0 && l.balance != null && prevBal != null) {
      sign = l.balance! >= prevBal ? 1 : -1;
    }
    if (sign == 0) sign = _looksLikeMoneyIn([l.desc, ...l.details]) ? 1 : -1;
    lines.add(
      StatementLine(l.date, l.desc, l.details, l.amount * sign, l.balance),
    );
    if (l.balance != null) prevBal = l.balance;
  }
  return Statement(
    accountNo,
    stDate,
    opening,
    closing,
    lines,
    bank: bankOf(input),
  );
}

class _RawLine {
  final DateTime date;
  final String desc;
  final List<String> details;
  final int amount; // without sign
  final int sign; // printed: +1, -1, 0 unknown
  final int? balance;
  _RawLine(
    this.date,
    this.desc,
    this.details,
    this.amount,
    this.sign,
    this.balance,
  );
}

bool _looksLikeMoneyIn(List<String> text) {
  final u = text.join(' ').toUpperCase();
  return const [
    'CREDIT', 'DEPOSIT', 'PROFIT', 'HIBAH', 'DIVIDEN', 'REFUND', 'SALARY', //
    'GAJI', 'TRANSFER FR', 'TFR FR', 'INWARD', 'RECEIVED',
  ].any(u.contains);
}

/// The bank's name, from the first rows of the statement.
String bankOf(List<String> rows) {
  final top = rows.take(15).join(' ').toUpperCase();
  // CIMB Clicks prints its name as a picture; its transfer codes give it away.
  if (rows
      .take(60)
      .any(
        (r) =>
            r.toUpperCase().contains('CASAOFFUS') ||
            r.toUpperCase().contains('CASAONUS'),
      )) {
    return 'CIMB';
  }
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
    ('TNG CARD', 'TnG'),
    ('TOUCH', 'TnG'),
  ]) {
    if (top.contains(k)) return name;
  }
  return '';
}

bool _looksLikeHeading(String upper) => const [
  'PAGE', 'MUKA', 'STATEMENT', 'PENYATA', 'TRANSACTION DESCRIPTION', //
  'URUSNIAGA', 'ENTRY DATE', 'TARIKH', 'PROTECTED BY PIDM', 'BALANCE',
  'MONEY IN', 'MONEY OUT', 'TRANSACTION DETAILS', 'ACCOUNT TYPE',
].any(upper.contains);

/// The likely merchant or person among the detail rows.
String merchantOf(String desc, List<String> details) {
  bool noise(String s) {
    final u = s.toUpperCase();
    return RegExp(r'^[\d\s*/.-]+$').hasMatch(s) ||
        RegExp(r'^(QR|REF|FPX|ID|MBBQR)\s?\d').hasMatch(u) ||
        const [
          'DUITNOW', 'FUND TRANSFER', 'AUTO-DEDUCTION', 'PAYMENT VIA', //
          'MBB CT', 'IBG', 'INTERBANK', 'TRANSFER FROM', 'TRANSFER TO',
          'CASAOFFUS', 'CASAONUS', 'I-PAYMENT', 'POS DEBIT', 'MYDEBIT', //
          'JOMPAY', 'INSTANT TRANSFER', 'DEBIT CARD',
        ].any(u.contains);
  }

  for (final d in details) {
    // Payment-type words in front ("DUITNOW QR CUBEBISTRO", bank apps),
    // a QR reference after the name, a trailing "*", and a leading
    // date-number like "20261226PLUS TOLL".
    var s = d
        .replaceFirst(
          RegExp(
            r'^(DUITNOW QR|MAE QR|DUITNOW TO ACCOUNT|MBB CT-?|IBK FUND TFR (TO|FR) A/C)\s+',
            caseSensitive: false,
          ),
          '',
        )
        .replaceFirst(RegExp(r'\*?\s*QR\d+\s*$'), '')
        .replaceAll(RegExp(r'\s*\*+\s*$'), '')
        .replaceFirst(RegExp(r'^\d{6,}(?=[A-Za-z])'), '')
        .trim();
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

/// Bank-app screenshots (rows from rowsFromBoxes, several screenshots in
/// order): no balances, so only the list of transactions.
/// - The date is a heading over its items (Maybank app: "20 Dec 2026") or a
///   line inside the item (TnG app: "16/12/2026 18:22:27").
/// - Amounts look like "-RM 51.00" (out) or "RM 100.00" (in); "+RM" too.
/// - Items overlapping between two screenshots are counted once.
Statement parseScreenshotRows(List<String> rows) {
  final amountRe = RegExp(
    r'([+-−])?\s?RM\s?((?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2})',
  );
  final dateRe = RegExp(
    r'\b(\d{1,2})[/-](\d{1,2})[/-](\d{4})\b|\b(\d{1,2}) ([A-Za-z]{3})[a-z]* (\d{4})\b',
  );
  DateTime? dateOf(String s) {
    final m = dateRe.firstMatch(s);
    if (m == null) return null;
    if (m.group(1) != null) {
      final d = int.parse(m.group(1)!), mo = int.parse(m.group(2)!);
      if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
      return DateTime(int.parse(m.group(3)!), mo, d);
    }
    final mo = _months.indexOf(m.group(5)!.toUpperCase()) + 1;
    if (mo == 0) return null;
    return DateTime(int.parse(m.group(6)!), mo, int.parse(m.group(4)!));
  }

  // Blocks: rows between blank rows.
  final blocks = <List<String>>[];
  var cur = <String>[];
  for (final r in rows) {
    if (r.trim().isEmpty) {
      if (cur.isNotEmpty) blocks.add(cur);
      cur = [];
    } else {
      cur.add(r.trim());
    }
  }
  if (cur.isNotEmpty) blocks.add(cur);

  DateTime? heading;
  final seen = <String>{};
  final lines = <StatementLine>[];
  for (final block in blocks) {
    // A block may hold a date heading and the first item under it.
    final parts = <List<String>>[];
    var part = <String>[];
    for (final r in block) {
      final isHeading =
          dateOf(r) != null &&
          !amountRe.hasMatch(r) &&
          r.replaceAll(dateRe, '').trim().length < 3;
      if (isHeading && part.isEmpty && block.length > 1) {
        heading = dateOf(r);
        continue;
      }
      part.add(r);
    }
    // Two amounts in one block (no clear gap between items): one item per
    // amount row, with the rows around it until the next amount.
    final amountRows = [
      for (var i = 0; i < part.length; i++)
        if (amountRe.hasMatch(part[i])) i,
    ];
    if (amountRows.length > 1) {
      for (var k = 0; k < amountRows.length; k++) {
        final from = k == 0 ? 0 : amountRows[k];
        final to = k == amountRows.length - 1 ? part.length : amountRows[k + 1];
        parts.add(part.sublist(from, to));
      }
    } else {
      parts.add(part);
    }
    for (final p in parts) {
      final text = p.join('  ');
      final am = amountRe.allMatches(text).toList();
      if (am.length != 1) {
        // A lone date row is a heading for what follows.
        final d = dateOf(text);
        if (am.isEmpty &&
            d != null &&
            text.replaceAll(dateRe, '').trim().length < 3) {
          heading = d;
        }
        continue;
      }
      final m = am.single;
      final date = dateOf(text.replaceRange(m.start, m.end, '')) ?? heading;
      if (date == null) continue;
      var sen = (double.parse(m.group(2)!.replaceAll(',', '')) * 100).round();
      final sign = m.group(1);
      if (sign == '-' || sign == '−') sen = -sen;
      final descRows = [
        for (final r in p)
          r
              .replaceAll(amountRe, '')
              .replaceAll(
                RegExp(r'\b\d{1,2}/\d{1,2}/\d{4}( \d{1,2}:\d{2}(:\d{2})?)?'),
                '',
              )
              .trim()
              .replaceAll(RegExp(r'\s{2,}'), ' '),
      ]..removeWhere((r) => r.isEmpty);
      final desc = descRows.isEmpty ? '' : descRows.first;
      final key = '${date.toIso8601String()}|$sen|${descRows.join('|')}';
      if (!seen.add(key)) continue; // same item on two screenshots
      lines.add(StatementLine(date, desc, descRows, sen, null));
    }
  }
  lines.sort((a, b) => a.date.compareTo(b.date));
  return Statement('', null, null, null, lines, bank: bankOf(rows));
}
