import 'package:akarapps/features/cash/logic/pattern.dart';
import 'package:akarapps/features/cash/models/cash_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CashEntry ex(
    int sen,
    DateTime t, {
    String note = '',
    String cat = 'makan',
    String sub = 'Malam',
  }) => CashEntry(
    type: EntryType.expense,
    amountSen: sen,
    accountId: 'a',
    categoryId: cat,
    sub: sub,
    note: note,
    time: t,
  );

  // Dinner out: Fridays and Saturdays at 8pm, Sep to Nov 2026.
  final dinners = [
    for (
      var d = DateTime(2026, 9, 4);
      d.isBefore(DateTime(2026, 12));
      d = d.add(const Duration(days: 7))
    ) ...[
      ex(1200, DateTime(d.year, d.month, d.day, 20, 15)),
      ex(
        1500,
        DateTime(d.year, d.month, d.day + 1, 20, 40),
        note: 'nasi kandar · Pelita',
      ),
    ],
  ];
  final other = [
    ex(
      5000,
      DateTime(2026, 10, 1, 9),
      cat: 'runcit',
      sub: 'Dapur',
      note: 'Jaya Grocer',
    ),
    ex(
      4000,
      DateTime(2026, 10, 9, 9),
      cat: 'makan',
      sub: 'Sarapan',
      note: 'Pelita',
    ),
  ];
  final all = [...dinners, ...other];

  test('similar: same category and sub, or same place', () {
    expect(similarTo(dinners.first, all).length, dinners.length);
    final pelita = similarTo(dinners[1], all, byPlace: true);
    expect(pelita.length, dinners.length ~/ 2 + 1); // + breakfast at Pelita
  });

  test('when it happens', () {
    final p = Pattern(similarTo(dinners.first, all));
    expect(p.count, 26);
    expect(p.averageSen, 1350);
    expect(p.byWeekday[4] + p.byWeekday[5], 26); // Fri + Sat
    expect(p.weekendShare, 1.0);
    expect(p.byTimeOfDay, [0, 0, 0, 26, 0]); // evening
    expect(p.everyDays, isNotNull);
    final m = p.monthly(DateTime(2026, 11), months: 3);
    expect(m.reduce((a, b) => a + b), p.totalSen);
    final ai = p.summaryForAi('Makan > Malam', DateTime(2026, 11, 30));
    expect(ai, contains('Times: 26'));
    expect(ai, contains('Fri 13'));
    expect(ai, contains('nasi kandar · Pelita'));
  });

  test('times not recorded: no time-of-day split', () {
    final p = Pattern([
      ex(100, DateTime(2026, 1, 1)),
      ex(100, DateTime(2026, 1, 2)),
    ]);
    expect(p.byTimeOfDay, isNull);
  });

  test('search: all words, any field, amounts', () {
    String cat(String? id) => id == 'runcit' ? 'Runcit' : 'Makan';
    String acc(String? id) => 'MBB';
    expect(
      searchEntries(all, 'jaya', categoryName: cat, accountName: acc).length,
      1,
    );
    expect(
      searchEntries(
        all,
        'runcit dapur',
        categoryName: cat,
        accountName: acc,
      ).length,
      1,
    );
    expect(
      searchEntries(all, '15.00', categoryName: cat, accountName: acc).length,
      13,
    );
    expect(
      searchEntries(
        all,
        'pelita mbb',
        categoryName: cat,
        accountName: acc,
      ).length,
      14,
    );
    expect(
      searchEntries(all, '', categoryName: cat, accountName: acc),
      isEmpty,
    );
  });
}
