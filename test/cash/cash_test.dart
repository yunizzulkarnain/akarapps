import 'package:akarapps/app/lang.dart';

import 'dart:convert';
import 'dart:io';

import 'package:akarapps/features/cash/logic/amount_mask.dart';
import 'package:akarapps/features/cash/logic/cash_summary.dart';
import 'package:akarapps/features/cash/logic/money.dart';
import 'package:akarapps/features/cash/models/cash_models.dart';
import 'package:akarapps/features/cash/services/cash_book.dart';
import 'package:akarapps/features/cash/services/cash_widget_sync.dart';
import 'package:akarapps/features/cash/services/money_manager_import.dart';
import 'package:akarapps/features/cash/services/receipts.dart';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

CashEntry spend(int sen, DateTime t, {String cat = 'c1', String acc = 'a1'}) =>
    CashEntry(
      type: EntryType.expense,
      amountSen: sen,
      accountId: acc,
      categoryId: cat,
      time: t,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('money', () {
    test('formatRm adds commas and two decimals', () {
      expect(formatRm(0), 'RM 0.00');
      expect(formatRm(5), 'RM 0.05');
      expect(formatRm(123450), 'RM 1,234.50');
      expect(formatRm(926913), 'RM 9,269.13');
      expect(formatRm(-287783), '-RM 2,877.83');
      expect(formatRm(100000000, withSymbol: false), '1,000,000.00');
    });

    test('showRm hides amounts while the eye is closed', () {
      expect(showRm(123450), 'RM 1,234.50');
      AmountMask.hidden.value = true;
      addTearDown(() => AmountMask.hidden.value = false);
      expect(showRm(123450), 'RM •••');
      expect(showRm(5, withSymbol: false), '•••');
      expect(formatRm(123450), 'RM 1,234.50'); // edit screens stay real
    });

    test('receipt names get an extension from the file contents', () {
      expect(Receipts.withExtension('a.jpg', [0]), 'a.jpg');
      expect(
        Receipts.withExtension('scan', [0x25, 0x50, 0x44, 0x46]),
        'scan.pdf',
      );
      expect(
        Receipts.withExtension('pic', [0xFF, 0xD8, 0xFF, 0xE0]),
        'pic.jpg',
      );
      final xlsx = [0x50, 0x4B, 0x03, 0x04, ...'..xl/workbook.xml'.codeUnits];
      expect(
        Receipts.withExtension('Money Manager - Excel', xlsx),
        'Money Manager - Excel.xlsx',
      );
      expect(Receipts.withExtension('x', [1, 2, 3]), 'x');
    });

    test('parseRm reads what people type', () {
      expect(parseRm('12'), 1200);
      expect(parseRm('12.5'), 1250);
      expect(parseRm('12.50'), 1250);
      expect(parseRm('1,200.05'), 120005);
      expect(parseRm(' RM 3 '), 300);
      expect(parseRm(''), isNull);
      expect(parseRm('0'), isNull);
      expect(parseRm('1.234'), isNull);
      expect(parseRm('abc'), isNull);
    });

    test('month and day labels follow the language', () {
      expect(monthLabel(DateTime(2026, 8)), 'Aug 2026');
      expect(dayShort(DateTime(2026, 11, 29)), 'Sun');
      Lang.current.value = AppLang.ms;
      addTearDown(() => Lang.current.value = AppLang.en);
      expect(monthLabel(DateTime(2026, 8)), 'Ogo 2026');
      expect(dayShort(DateTime(2026, 11, 29)), 'Ahd');
    });
  });

  group('summary', () {
    final day = DateTime(2026, 11, 29, 12);
    final entries = [
      spend(3050, day),
      spend(15360, day.subtract(const Duration(days: 1))),
      CashEntry(
        type: EntryType.income,
        amountSen: 516910,
        accountId: 'a1',
        categoryId: 'gaji',
        time: DateTime(2026, 11, 26),
      ),
      CashEntry(
        type: EntryType.transfer,
        amountSen: 10000,
        accountId: 'a1',
        toAccountId: 'a2',
        time: day,
      ),
      spend(999, DateTime(2026, 10, 31)), // last month
    ];

    test('transfers are not income or spending', () {
      final t = totalsOf(inMonth(entries, day));
      expect(t.incomeSen, 516910);
      expect(t.expenseSen, 3050 + 15360);
      expect(t.netSen, 516910 - 18410);
      expect(totalsOf(onDay(entries, day)).expenseSen, 3050);
    });

    test('account balance counts transfers both ways', () {
      final a1 = CashAccount(id: 'a1', name: 'CIMB', openingSen: 100000);
      final a2 = CashAccount(id: 'a2', name: 'Tabung');
      expect(
        balanceOf(a1, entries),
        100000 - 3050 - 15360 + 516910 - 10000 - 999,
      );
      expect(balanceOf(a2, entries), 10000);
    });

    test('groupByDay: newest day first', () {
      final days = groupByDay(inMonth(entries, day));
      expect(days.first.key, DateTime(2026, 11, 29));
      expect(days.first.value.length, 2);
      expect(days.last.key, DateTime(2026, 11, 26));
    });

    test('topCategoryIds: most used first, then fallback', () {
      final now = DateTime(2026, 11, 29);
      final list = [
        spend(1, now, cat: 'makan'),
        spend(1, now, cat: 'minyak'),
        spend(1, now, cat: 'minyak'),
        spend(1, DateTime(2026, 9, 1), cat: 'old'), // older than 30 days
      ];
      expect(topCategoryIds(list, now, fallback: ['runcit', 'makan']), [
        'minyak',
        'makan',
        'runcit',
      ]);
    });
  });

  test('opening the book twice at once gives the same book', () async {
    // getApplicationDocumentsDirectory needs a fake in tests.
    final dir = await Directory.systemTemp.createTemp('akarcash');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => dir.path,
        );
    final both = await Future.wait([CashBook.open(), CashBook.open()]);
    expect(identical(both[0], both[1]), isTrue);
    await dir.delete(recursive: true);
  });

  test('entry JSON round trip keeps every field', () {
    final e = CashEntry(
      type: EntryType.transfer,
      amountSen: 1234,
      accountId: 'a',
      toAccountId: 'b',
      note: 'aircond compressor',
      time: DateTime(2026, 11, 27, 9, 30),
    );
    final back = CashEntry.fromJson(jsonDecode(jsonEncode(e.toJson())));
    expect(back.id, e.id);
    expect(back.type, EntryType.transfer);
    expect(back.toAccountId, 'b');
    expect(back.note, 'aircond compressor');
    expect(back.time, e.time);
    expect(back.updatedAt, e.updatedAt);
  });

  test('saves at the same moment do not clash', () async {
    final dir = await Directory.systemTemp.createTemp('akarcash');
    final file = File('${dir.path}/akarcash.json');
    final book = await CashBook.loadFrom(file);
    final acc = book.accounts.first.id;
    // Many saves at once (sync, a receipt, an entry...) used to fail with
    // "Cannot rename ... .tmp".
    await Future.wait([
      for (var i = 0; i < 20; i++)
        book.putEntry(spend(100 + i, DateTime.now(), acc: acc)),
    ]);
    final again = await CashBook.loadFrom(file);
    expect(again.entries.length, 20);
  });

  test('book saves to a file, loads back, and hides deleted items', () async {
    final dir = await Directory.systemTemp.createTemp('akarcash');
    final file = File('${dir.path}/akarcash.json');
    final book = await CashBook.loadFrom(file); // no file yet -> defaults
    expect(book.accounts, isNotEmpty);
    final makan = book.categories(income: false).first;
    final e = spend(
      500,
      DateTime.now(),
      cat: makan.id,
      acc: book.accounts.first.id,
    );
    await book.putEntry(e);
    final other = spend(700, DateTime.now(), acc: book.accounts.first.id);
    await book.putEntry(other);
    await book.deleteEntry(other);

    final again = await CashBook.loadFrom(file);
    expect(again.entries.map((x) => x.id), [e.id]);
    expect(again.lastAccountId, book.accounts.first.id);

    final w = jsonDecode(CashWidgetSync.buildJson(again, DateTime.now()));
    expect(w['todayText'], 'RM 5.00');
    expect((w['quick'] as List).first['id'], makan.id);
    expect((w['quick'] as List).length, 3);
    await dir.delete(recursive: true);
  });
  group('Money Manager import', () {
    const h = [
      'Date',
      'Account',
      'Category',
      'Subcategory',
      'Note',
      'MYR',
      'Income/Expense',
      'Tag',
      'Description',
      'Amount',
      'Currency',
      'Account',
    ];
    final t = DateTime(2026, 11, 28, 13, 12);
    List<Object?> row(
      String acc,
      String cat,
      String sub,
      double rm,
      String type, {
      String note = '',
      String desc = '',
    }) => [t, acc, cat, sub, note, rm, type, '', desc, '$rm', 'MYR', rm];

    test('expenses, income, transfers and duplicate rows', () {
      final coffee = row('MBB', 'Makan', 'Kudap', 5, 'Expense');
      final r = MoneyManagerImport.parse([
        h,
        row(
          'CIMBSA',
          'Makan',
          'Sarapan',
          41.5,
          'Expense',
          note: 'nasi',
          desc: 'kedai',
        ),
        coffee,
        coffee, // same row twice: both kept
        row('CIMBSA', 'Salary', '', 5169.1, 'Income'),
        row('CIMBSA', 'Cash', '', 100, 'Transfer-Out'),
        ['bad row'],
      ]);
      expect(r.entries.length, 5);
      expect(r.skipped, 1);
      expect(r.entries.map((e) => e.id).toSet().length, 5);
      final names = {for (final a in r.accounts) a.id: a};
      final cimb = r.accounts.firstWhere((a) => a.name == 'CIMBSA');
      final cash = r.accounts.firstWhere((a) => a.name == 'Cash');
      expect(cash.group, 'Cash');
      expect(balanceOf(cimb, r.entries), 516910 - 4150 - 10000);
      expect(balanceOf(cash, r.entries), 10000);
      final makan = r.categories.firstWhere((c) => c.name == 'Makan');
      expect(makan.subs, containsAll(['Sarapan', 'Kudap']));
      expect(makan.emoji, '🍛');
      expect(r.entries.first.note, 'nasi');
      expect(r.entries.first.description, 'kedai');
      expect(names.length, 3);

      // Importing the same rows again gives the same ids (no doubles).
      final again = MoneyManagerImport.parse([h, coffee, coffee]);
      expect(
        again.entries.map((e) => e.id).toSet(),
        r.entries.skip(1).take(2).map((e) => e.id).toSet(),
      );
    });

    test('a real .xlsx file parses in the background isolate', () async {
      // A minimal .xlsx made by hand: texts inline, the date as an Excel
      // day number with a date style (46355.835... = 29 Nov 2026 12:02).
      String cell(String ref, Object v) => v is String
          ? '<c r="$ref" t="inlineStr"><is><t>$v</t></is></c>'
          : '<c r="$ref"${ref.startsWith('A') ? ' s="1"' : ''}><v>$v</v></c>';
      String row(int n, List<Object> vals) =>
          '<row r="$n">${[for (var i = 0; i < vals.length; i++) cell('${String.fromCharCode(65 + i)}$n', vals[i])].join()}</row>';
      final serial = 46355 + (12 * 60 + 2) / 1440;
      final xml = <String, String>{
        'xl/workbook.xml': '<workbook xmlns:r="r"><sheets><sheet name="S" sheetId="1" r:id="rId1"/></sheets></workbook>',
        'xl/_rels/workbook.xml.rels': '<Relationships><Relationship Id="rId1" Target="worksheets/sheet1.xml"/></Relationships>',
        'xl/styles.xml': '<styleSheet><cellXfs><xf numFmtId="0"/><xf numFmtId="22"/></cellXfs></styleSheet>',
        'xl/worksheets/sheet1.xml':
            '<worksheet><sheetData>${row(1, h)}${row(2, [serial, 'CIMBSA', 'Makan', 'Rarau', '', 30.5, 'Expense', '', '', '30.5', 'MYR', 30.5])}</sheetData></worksheet>',
      };
      final zip = Archive();
      xml.forEach((name, text) => zip.add(ArchiveFile.string(name, text)));
      final bytes = Uint8List.fromList(ZipEncoder().encode(zip));
      final fresh = CashBook.fresh();
      final r = await parseInBackground(
        bytes,
        fresh.accounts,
        fresh.categories(income: false),
      );
      expect(r.entries.single.amountSen, 3050);
      expect(r.entries.single.sub, 'Rarau');
      expect(r.entries.single.time, DateTime(2026, 11, 29, 12, 2));
    });

    test('missing column is a clear error', () {
      expect(
        () => MoneyManagerImport.parse([
          ['Date', 'Account'],
        ]),
        throwsFormatException,
      );
    });
  });
}
