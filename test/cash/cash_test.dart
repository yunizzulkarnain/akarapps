import 'dart:convert';
import 'dart:io';

import 'package:akarapps/features/cash/logic/cash_summary.dart';
import 'package:akarapps/features/cash/logic/money.dart';
import 'package:akarapps/features/cash/models/cash_models.dart';
import 'package:akarapps/features/cash/services/cash_book.dart';
import 'package:akarapps/features/cash/services/cash_widget_sync.dart';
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

    test('Malay month and day labels', () {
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
      expect(
        topCategoryIds(list, now, fallback: ['runcit', 'makan']),
        ['minyak', 'makan', 'runcit'],
      );
    });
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
}
