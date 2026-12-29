import 'dart:io';

import 'package:akarapps/features/cash/logic/merchants.dart';
import 'package:akarapps/features/cash/models/cash_models.dart';
import 'package:akarapps/features/cash/statements/reconcile.dart';
import 'package:akarapps/features/cash/statements/statement_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Rows as pdfRows gives them for a made-up Maybank statement (same layout
  // as the real one; names and numbers are not real).
  final rows = File('test/cash/fixtures/maybank_sample_rows.txt')
      .readAsLinesSync();

  group('statement parser', () {
    final st = parseStatement(rows);

    test('reads header, lines, balances', () {
      expect(st.accountNo, '168603-999999');
      expect(st.bank, 'Maybank');
      expect(st.date, DateTime(2026, 10, 31));
      expect(st.openingSen, 14155);
      expect(st.closingSen, -81159);
      expect(st.lines.length, 5);
      expect(st.lines.map((l) => l.amountSen), [
        60000,
        -43100,
        -744,
        -2850,
        -108620,
      ]);
      expect(st.lines.first.date, DateTime(2026, 10, 2));
      expect(st.balancesAddUp, isTrue);
    });

    test('details and merchant', () {
      final cafe = st.lines[3];
      expect(cafe.desc, 'IBK FUND TFR FR A/C');
      expect(cafe.details, ['Sri Delima Cafe *', 'QR77321804', 'DUITNOW QR']);
      expect(cafe.merchant, 'Sri Delima Cafe');
      expect(st.lines[4].merchant, 'Jaya Grocer Sample');
      expect(st.lines[1].merchant, 'Mfb Hire Purchase');
      expect(st.lines[2].merchant, 'Korban');
      expect(st.lines[2].isSavingsGoal, isTrue);
    });

    test('no +/- printed: direction from the balance', () {
      final s = parseStatement([
        'OPENING BALANCE  100.00',
        '01/11/26  DUITNOW TRANSFER  20.00  80.00',
        '02/11/26  SALARY  1,000.00  1,080.00',
      ]);
      expect(s.lines.map((l) => l.amountSen), [-2000, 100000]);
      expect(s.balancesAddUp, isTrue);
    });

    test('a misread balance is caught', () {
      final s = parseStatement([
        'OPENING BALANCE  100.00',
        '01/11/26  A  20.00-  80.00',
        '02/11/26  B  5.00-  70.00',
      ]);
      expect(s.balancesAddUp, isFalse);
    });
  });

  test('CIMB Clicks layout: newest first, date mid-cell, Money In/Out', () {
    // Made-up rows in the shape pdfRows gives for a CIMB Clicks export.
    final st = parseStatement(
      File('test/cash/fixtures/cimb_clicks_sample_rows.txt').readAsLinesSync(),
    );
    expect(st.bank, 'CIMB');
    expect(st.accountNo, '70 1234567 8');
    expect(st.lines.length, 5);
    // Put in date order; directions from the balances.
    expect(st.lines.map((l) => l.date.day), [25, 26, 27, 28, 29]);
    expect(st.lines.map((l) => l.amountSen), [-5000, 20000, -271, -640, -1560]);
    expect(st.balancesAddUp, isTrue);
    expect(st.lines.map((l) => l.merchant), [
      'Fpxpay Sample Services Sdn Bhd.',
      'Sample Friend Bin B',
      'Plus Toll Lane-ec Sample',
      'Sample Person Binti A',
      'Sample Kedai Runcit',
    ]);
  });

  group('reconcile', () {
    final st = parseStatement(rows);
    const acc = 'mbb';
    CashEntry ex(
      int sen,
      DateTime t, {
      String note = '',
      String cat = 'makan',
    }) => CashEntry(
      type: EntryType.expense,
      amountSen: sen,
      accountId: acc,
      categoryId: cat,
      note: note,
      time: t,
    );
    final hire = ex(
      43100,
      DateTime(2026, 10, 2, 9),
      note: 'Myvi',
      cat: 'kereta',
    );
    final cafe = ex(2800, DateTime(2026, 10, 10, 20), note: 'makan malam');
    final grocer = ex(108620, DateTime(2026, 10, 20), note: 'barang dapur');
    final other = ex(1500, DateTime(2026, 10, 15), note: 'tunai');
    final elsewhere = CashEntry(
      type: EntryType.expense,
      amountSen: 744,
      accountId: 'cimb',
      categoryId: 'x',
      time: DateTime(2026, 10, 5),
    );
    final r = reconcile(st, [hire, cafe, grocer, other, elsewhere], acc);

    test('matched, differs, missing, extra', () {
      expect(r.lines.map((l) => l.state), [
        LineState.missing, // +600 transfer in: not entered
        LineState.matched, // hire purchase
        LineState.missing, // Korban goal (the 7.44 is on another account)
        LineState.differs, // cafe 28.50 vs 28.00
        LineState.matched, // grocer, one day apart
      ]);
      expect(r.lines[1].entry, hire);
      expect(r.lines[3].entry, cafe);
      expect(r.extra, [other]);
    });

    test('merchant into note, category guess', () {
      expect(
        noteWithMerchant('barang dapur', 'Jaya Grocer'),
        'barang dapur · Jaya Grocer',
      );
      expect(noteWithMerchant('', 'Jaya Grocer'), 'Jaya Grocer');
      expect(
        noteWithMerchant('Jaya Grocer Cyberjaya', 'jaya grocer'),
        'Jaya Grocer Cyberjaya',
      );
      final past = [
        ex(100, DateTime(2026, 9, 1), note: 'Sri Delima', cat: 'makan'),
        ex(100, DateTime(2026, 9, 2), note: 'sri delima cafe', cat: 'makan'),
        ex(100, DateTime(2026, 9, 3), note: 'sri kembangan', cat: 'kereta'),
      ];
      expect(guessCategory('Sri Delima Cafe', past)?.$1, 'makan');
      expect(guessCategory('Unknown Shop', past), isNull);
    });
  });

  test('balance gap: start, end, this month', () {
    final st = parseStatement(rows);
    // Opening 141.55; lines +600, -431, -7.44, -28.50, -1,086.20; end -811.59.
    final acc = CashAccount(id: 'mbb', name: 'MBB', openingSen: 14155);
    CashEntry ex(int sen, DateTime t, {bool income = false}) => CashEntry(
      type: income ? EntryType.income : EntryType.expense,
      amountSen: sen,
      accountId: 'mbb',
      categoryId: 'c',
      time: t,
    );
    // Recorded everything except the +600 transfer in.
    final mine = [
      ex(43100, DateTime(2026, 10, 2, 9)),
      ex(744, DateTime(2026, 10, 5)),
      ex(2850, DateTime(2026, 10, 10)),
      ex(108620, DateTime(2026, 10, 19)),
      ex(500, DateTime(2026, 11, 2)), // next month: not counted
    ];
    final g = balanceGap(st, mine, acc);
    expect(g.bankStart, 14155);
    expect(g.mineStart, 14155);
    expect(g.startGap, 0);
    expect(g.bankEnd, -81159);
    expect(g.mineEnd, -81159 - 60000);
    expect(g.endGap, 60000);
    expect(g.thisMonth, 60000);
  });

  test('same-day pairs win when the same amount repeats', () {
    // Bank: RM 50 on the 23rd and on the 25th. AkarCash: both recorded.
    final st = parseStatement([
      'OPENING BALANCE  200.00',
      '23/12/26  KEDAI A  50.00-  150.00',
      '25/12/26  SUMBANGAN  50.00-  100.00',
    ]);
    CashEntry ex(DateTime t) => CashEntry(
      type: EntryType.expense,
      amountSen: 5000,
      accountId: 'a',
      categoryId: 'c',
      time: t,
    );
    final on25 = ex(DateTime(2026, 12, 25, 18));
    final on23 = ex(DateTime(2026, 12, 23, 9));
    // Listed the 25th first: going line by line would give it to the 23rd.
    final r = reconcile(st, [on25, on23], 'a');
    expect(r.lines.map((l) => l.state), [LineState.matched, LineState.matched]);
    expect(r.lines[0].entry, on23);
    expect(r.lines[1].entry, on25);
  });

  test('Maybank: jumbled account label, Chinese headings, QR refs', () {
    final st = parseStatement([
      'SAMPLE NAME  結單日期  :  30/11/26',
      'AC戶CO號UNT  :  168603-999999',
      'BEGINNING BALANCE  20.00',
      '27/11/26 TRANSFER FROM A/C  5.70-  14.30',
      'MBBQR2102183  *',
      '11114147403653',
      '進支日期  進支項說明  银碼  結單存餘',
    ]);
    expect(st.accountNo, '168603-999999');
    expect(
      st.lines.single.details,
      [
        'MBBQR2102183  *',
        '11114147403653',
      ].map((d) => d.replaceAll(RegExp(r'\s{2,}'), ' ')),
    );
    expect(st.lines.single.merchant, 'Transfer From A/c');
  });

  test('BSN layout: "01NOV" dates without a year, Baki Hadapan', () {
    final st = parseStatement(
      File('test/cash/fixtures/bsn_sample_rows.txt').readAsLinesSync(),
    );
    expect(st.bank, 'BSN');
    expect(st.openingSen, 10336);
    expect(st.lines.map((l) => l.date), [
      DateTime(2026, 11, 1),
      DateTime(2026, 11, 1),
      DateTime(2026, 11, 16),
    ]);
    expect(st.lines.map((l) => l.amountSen), [120000, -112155, -800]);
    expect(st.balancesAddUp, isTrue);
  });

  test('no year printed: dates after the statement date are last year', () {
    final st = parseStatement([
      'Tarikh Penyata / Statement Date: 02/01/2027',
      'Baki Hadapan  10.00',
      '30DEC  Debit Card Charge  8.00-  2.00',
    ]);
    expect(st.lines.single.date, DateTime(2026, 12, 30));
  });

  group('merchants', () {
    CashEntry ex(int sen, DateTime t, String note, {String cat = 'makan'}) =>
        CashEntry(
          type: EntryType.expense,
          amountSen: sen,
          accountId: 'a',
          categoryId: cat,
          note: note,
          time: t,
        );
    final list = [
      ex(
        8620,
        DateTime(2026, 10, 19),
        'barang dapur · Jaya Grocer',
        cat: 'runcit',
      ),
      ex(5000, DateTime(2026, 11, 2), 'jaya grocer', cat: 'runcit'),
      ex(9000, DateTime(2026, 7, 1), 'Jaya Grocer', cat: 'runcit'), // too old
      for (var i = 1; i <= 7; i++) ex(450, DateTime(2026, 12, i), 'Calendula'),
      ex(10000, DateTime(2026, 12, 1), 'once only'),
      ex(300, DateTime(2026, 12, 2), ''),
      for (var i = 1; i <= 2; i++)
        CashEntry(
          type: EntryType.expense,
          amountSen: 2000,
          accountId: 'a',
          categoryId: 'runcit',
          sub: 'Tesco/Mydin',
          time: DateTime(2026, 11, i),
        ),
    ];
    final s = merchantStats(list, DateTime(2026, 12));

    test('groups by the place in the note, last 3 months', () {
      expect(s.map((m) => m.name), ['Jaya Grocer', 'Tesco/Mydin', 'Calendula']);
      expect(s.first.totalSen, 13620);
      expect(s.first.count, 2);
      expect(s.first.monthSen, [8620, 5000, 0]);
      expect(s.first.categoryId, 'runcit');
    });

    test('small but often', () {
      expect(s[2].count, 7);
      expect(s[2].averageSen, 450);
      expect(s[2].smallButOften, isTrue);
      expect(s.first.smallButOften, isFalse);
    });
  });
}
