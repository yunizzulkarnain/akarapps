import 'dart:convert';

import 'package:akarapps/features/cash/logic/shop_items.dart';
import 'package:akarapps/features/cash/models/cash_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CashEntry shop(DateTime t, List<ShopItem> items) => CashEntry(
    type: EntryType.expense,
    amountSen: itemsTotal(items),
    accountId: 'a',
    categoryId: 'runcit',
    sub: "Lotus's",
    items: items,
    time: t,
  );

  test('items survive the trip to JSON and back', () {
    final e = shop(DateTime(2027, 1, 2), const [
      ShopItem(code: '9556001234567', name: 'Milo 1kg', priceSen: 2599),
      ShopItem(name: 'Bawang', qty: 0.5, priceSen: 350),
    ]);
    final back = CashEntry.fromJson(jsonDecode(jsonEncode(e.toJson())));
    expect(back.items.length, 2);
    expect(back.items[0].code, '9556001234567');
    expect(back.items[0].name, 'Milo 1kg');
    expect(back.items[1].qty, 0.5);
    expect(back.items[1].priceSen, 350);
    expect(back.items[1].unitSen, 700);
    // No items: nothing extra in the JSON (old entries stay the same).
    expect(
      shop(DateTime(2027), const []).toJson().containsKey('items'),
      isFalse,
    );
  });

  test('a barcode seen before brings back its latest name and price', () {
    final all = [
      shop(DateTime(2027, 1, 2), const [
        ShopItem(code: '111', name: 'Milo 1kg', priceSen: 2599),
      ]),
      shop(DateTime(2027, 1, 9), const [
        ShopItem(code: '111', name: 'Milo 1kg', qty: 2, priceSen: 5398),
        ShopItem(code: '222', name: 'Gardenia', priceSen: 450),
      ]),
    ];
    final milo = lastItemFor('111', all)!;
    expect(milo.unitSen, 2699);
    expect(lastItemFor('222', all)!.name, 'Gardenia');
    expect(lastItemFor('999', all), isNull);
    expect(lastItemFor('', all), isNull);
  });
}
