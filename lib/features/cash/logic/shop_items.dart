import '../models/cash_models.dart';

/// Products seen before, so a scanned barcode fills in its name and last
/// price. Pure functions, easy to test.

/// The most recent item with this barcode in any entry, or null.
ShopItem? lastItemFor(String code, Iterable<CashEntry> all) {
  if (code.isEmpty) return null;
  ShopItem? found;
  DateTime? when;
  for (final e in all) {
    for (final i in e.items) {
      if (i.code == code && (when == null || e.time.isAfter(when))) {
        found = i;
        when = e.time;
      }
    }
  }
  return found;
}

/// Sum of the items' prices.
int itemsTotal(Iterable<ShopItem> items) =>
    items.fold(0, (s, i) => s + i.priceSen);
