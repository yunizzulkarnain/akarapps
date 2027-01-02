import 'package:akarapps/features/cash/logic/receipt_wanted.dart';
import 'package:akarapps/features/cash/models/cash_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2027, 1, 2, 12);
  CashEntry e(
    String note, {
    String sub = '',
    List<String> files = const [],
    EntryType type = EntryType.expense,
    int daysAgo = 0,
  }) => CashEntry(
    type: type,
    amountSen: 15430,
    accountId: 'a',
    categoryId: 'runcit',
    sub: sub,
    note: note,
    files: files,
    time: now.subtract(Duration(days: daysAgo)),
  );

  test('words come from a comma list, lower case', () {
    expect(receiptWords(' Lotus, TESCO ,, '), ['lotus', 'tesco']);
    expect(receiptWords(''), isEmpty);
  });

  test('a Lotus expense with no photo wants a receipt', () {
    const w = ['lotus', 'tesco'];
    expect(wantsReceipt(e('Barang dapur · Lotus\'s'), w), isTrue);
    expect(wantsReceipt(e('Tesco Kajang'), w), isTrue);
    expect(wantsReceipt(e('', sub: "Lotus's"), w), isTrue);
    expect(wantsReceipt(e('Lotus', files: ['r.jpg']), w), isFalse);
    expect(wantsReceipt(e('Mydin'), w), isFalse);
    expect(wantsReceipt(e('Lotus', type: EntryType.income), w), isFalse);
    expect(wantsReceipt(e('Lotus'), const []), isFalse);
  });

  test('remind once, only for recent entries', () {
    final fresh = e('Lotus');
    final old = e('Lotus', daysAgo: 10);
    final done = e('Lotus');
    expect(receiptsToRemind([fresh, old, done], ['lotus'], {done.id}, now), [
      fresh,
    ]);
  });
}
