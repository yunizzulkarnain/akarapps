import '../models/cash_models.dart';

/// Where the money goes, by place: built from entry notes.
/// "barang dapur · Jaya Grocer" counts for "Jaya Grocer" (the part after
/// the last "·", which the statement check adds); otherwise the whole note.
/// With no note, the subcategory stands in ("Tesco/CS/JGrocer/Mydin"), as
/// most old entries have no note.
class MerchantStat {
  final String name; // as written most often
  final int totalSen;
  final int count;
  final List<int> monthSen; // oldest month first
  final String? categoryId; // used most often with it
  MerchantStat(
    this.name,
    this.totalSen,
    this.count,
    this.monthSen,
    this.categoryId,
  );

  int get averageSen => count == 0 ? 0 : totalSen ~/ count;

  /// Many small buys: easy to miss, adds up.
  bool get smallButOften => count >= 6 && averageSen < 1500;
}

String merchantFromNote(String note) {
  final parts = note.split('·');
  return parts.last.trim();
}

/// Spending per place over the [months] months ending with [month],
/// biggest total first. Places seen only once are left out.
List<MerchantStat> merchantStats(
  Iterable<CashEntry> entries,
  DateTime month, {
  int months = 3,
}) {
  final start = DateTime(month.year, month.month - months + 1);
  final end = DateTime(month.year, month.month + 1);
  final groups = <String, List<CashEntry>>{};
  final names = <String, Map<String, int>>{};
  for (final e in entries) {
    if (e.deleted || !e.isExpense) continue;
    if (e.time.isBefore(start) || !e.time.isBefore(end)) continue;
    var name = merchantFromNote(e.note);
    if (name.isEmpty) name = e.sub.trim();
    if (name.length < 2) continue;
    final key = name.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    (groups[key] ??= []).add(e);
    final n = names[key] ??= {};
    n[name] = (n[name] ?? 0) + 1;
  }
  final out = <MerchantStat>[];
  groups.forEach((key, list) {
    if (list.length < 2) return;
    final perMonth = List.filled(months, 0);
    final cats = <String, int>{};
    var total = 0;
    for (final e in list) {
      total += e.amountSen;
      final i = (e.time.year - start.year) * 12 + e.time.month - start.month;
      perMonth[i] += e.amountSen;
      if (e.categoryId != null) {
        cats[e.categoryId!] = (cats[e.categoryId!] ?? 0) + 1;
      }
    }
    String pick(Map<String, int> m) =>
        m.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    out.add(
      MerchantStat(
        pick(names[key]!),
        total,
        list.length,
        perMonth,
        cats.isEmpty ? null : pick(cats),
      ),
    );
  });
  out.sort((a, b) => b.totalSen.compareTo(a.totalSen));
  return out;
}

/// Every expense for a place as [merchantStats] groups them (note place, or
/// the subcategory when there is no note).
List<CashEntry> entriesForPlace(Iterable<CashEntry> all, String name) {
  final key = name.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  return [
    for (final e in all)
      if (!e.deleted && e.isExpense)
        if ((merchantFromNote(e.note).isEmpty
                    ? e.sub.trim()
                    : merchantFromNote(e.note))
                .toLowerCase()
                .replaceAll(RegExp(r'\s+'), ' ') ==
            key)
          e,
  ];
}
