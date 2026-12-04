import '../models/cash_models.dart';
import 'merchants.dart';

/// Entries like [e]: same kind, category and subcategory. With [byPlace],
/// the same place in the note instead (any category), e.g. every
/// "Jaya Grocer".
List<CashEntry> similarTo(
  CashEntry e,
  Iterable<CashEntry> all, {
  bool byPlace = false,
}) {
  final place = merchantFromNote(e.note).toLowerCase();
  final list = [
    for (final x in all)
      if (!x.deleted &&
          x.type == e.type &&
          (byPlace && place.isNotEmpty
              ? merchantFromNote(x.note).toLowerCase() == place
              : x.categoryId == e.categoryId &&
                    x.sub == e.sub &&
                    x.toAccountId == e.toAccountId))
        x,
  ]..sort((a, b) => b.time.compareTo(a.time));
  return list;
}

/// When and how often a group of entries happens.
class Pattern {
  final List<CashEntry> entries; // newest first
  Pattern(Iterable<CashEntry> list)
    : entries = [...list]..sort((a, b) => b.time.compareTo(a.time));

  int get count => entries.length;
  int get totalSen => entries.fold(0, (s, e) => s + e.amountSen);
  int get averageSen => count == 0 ? 0 : totalSen ~/ count;
  DateTime? get first => entries.isEmpty ? null : entries.last.time;
  DateTime? get last => entries.isEmpty ? null : entries.first.time;

  /// Usual days between two (median), or null with fewer than 3.
  double? get everyDays {
    if (count < 3) return null;
    final days = <int>[
      for (var i = 0; i < count - 1; i++)
        _day(entries[i].time).difference(_day(entries[i + 1].time)).inDays,
    ]..sort();
    return days[days.length ~/ 2].toDouble();
  }

  /// Monday = index 0.
  List<int> get byWeekday {
    final w = List.filled(7, 0);
    for (final e in entries) {
      w[e.time.weekday - 1]++;
    }
    return w;
  }

  /// Day of month 1..31 = index 0..30.
  List<int> get byDayOfMonth {
    final d = List.filled(31, 0);
    for (final e in entries) {
      d[e.time.day - 1]++;
    }
    return d;
  }

  /// Morning (before 11), midday (11-15), afternoon (15-18),
  /// evening (18-22), night (22 on). Null when times were not recorded
  /// (all at midnight or noon).
  List<int>? get byTimeOfDay {
    final real = entries.where(
      (e) => !(e.time.minute == 0 && (e.time.hour == 0 || e.time.hour == 12)),
    );
    if (real.length < count / 2 || real.isEmpty) return null;
    final t = List.filled(5, 0);
    for (final e in real) {
      final h = e.time.hour;
      t[h < 11
          ? 0
          : h < 15
          ? 1
          : h < 18
          ? 2
          : h < 22
          ? 3
          : 4]++;
    }
    return t;
  }

  /// Totals for the [months] months ending with [end], oldest first.
  List<int> monthly(DateTime end, {int months = 12}) {
    final start = DateTime(end.year, end.month - months + 1);
    final m = List.filled(months, 0);
    for (final e in entries) {
      final i = (e.time.year - start.year) * 12 + e.time.month - start.month;
      if (i >= 0 && i < months) m[i] += e.amountSen;
    }
    return m;
  }

  /// Share (0..1) on the days around a month-end payday (25th to 3rd).
  double get paydayShare {
    if (count == 0) return 0;
    final n = entries.where((e) => e.time.day >= 25 || e.time.day <= 3).length;
    return n / count;
  }

  /// Share on Friday, Saturday and Sunday.
  double get weekendShare {
    if (count == 0) return 0;
    final w = byWeekday;
    return (w[4] + w[5] + w[6]) / count;
  }

  /// Last 3 months against the 3 before them, as a change (0.25 = +25%),
  /// or null when there is too little to compare.
  double? trend(DateTime now) {
    final m = monthly(now, months: 6);
    final before = m[0] + m[1] + m[2];
    final after = m[3] + m[4] + m[5];
    if (before == 0) return null;
    return (after - before) / before;
  }

  /// The pattern in plain text for the AI chat: numbers only, no account
  /// numbers, at most a few recent notes (short).
  String summaryForAi(String title, DateTime now, {List<String>? weekdays}) {
    const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const tod = ['morning', 'midday', 'afternoon', 'evening', 'night'];
    String rm(int sen) => (sen / 100).toStringAsFixed(2);
    final b = StringBuffer()
      ..writeln('Pattern: $title')
      ..writeln(
        'Times: $count, total RM ${rm(totalSen)}, '
        'average RM ${rm(averageSen)}',
      )
      ..writeln('From ${_d(first)} to ${_d(last)}');
    final every = everyDays;
    if (every != null) {
      b.writeln('Usually every ${every.toStringAsFixed(0)} days');
    }
    final w = byWeekday;
    b.writeln(
      'By weekday: ${[for (var i = 0; i < 7; i++) '${wd[i]} ${w[i]}'].join(', ')}',
    );
    final t = byTimeOfDay;
    if (t != null) {
      b.writeln(
        'By time of day: ${[for (var i = 0; i < 5; i++) '${tod[i]} ${t[i]}'].join(', ')}',
      );
    }
    b.writeln(
      'Share around payday (25th-3rd): ${(paydayShare * 100).round()}%',
    );
    final m = monthly(now);
    final start = DateTime(now.year, now.month - 11);
    b.writeln(
      'Last 12 months (RM): ${[for (var i = 0; i < 12; i++) '${_mon(DateTime(start.year, start.month + i))} ${rm(m[i])}'].join(', ')}',
    );
    final tr = trend(now);
    if (tr != null) {
      b.writeln(
        'Last 3 months vs 3 before: ${tr >= 0 ? '+' : ''}${(tr * 100).round()}%',
      );
    }
    final notes = {
      for (final e in entries.take(30))
        if (e.note.trim().isNotEmpty) e.note.trim(),
    }.take(8);
    if (notes.isNotEmpty) b.writeln('Recent notes: ${notes.join('; ')}');
    return b.toString();
  }
}

DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);
String _d(DateTime? t) => t == null ? '-' : '${t.day}/${t.month}/${t.year}';
String _mon(DateTime t) => const [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
][t.month - 1];

/// Entries whose note, category, subcategory, account or amount matches
/// [query] (all words must match; "11.50" also matches the amount).
List<CashEntry> searchEntries(
  Iterable<CashEntry> all,
  String query, {
  required String Function(String? categoryId) categoryName,
  required String Function(String? accountId) accountName,
}) {
  final words = query.toLowerCase().split(RegExp(r'\s+'))
    ..removeWhere((w) => w.isEmpty);
  if (words.isEmpty) return [];
  final list = <CashEntry>[];
  for (final e in all) {
    if (e.deleted) continue;
    final amount = (e.amountSen / 100).toStringAsFixed(2);
    final hay = [
      e.note,
      e.description,
      e.sub,
      categoryName(e.categoryId),
      accountName(e.accountId),
      if (e.toAccountId != null) accountName(e.toAccountId),
      amount,
    ].join(' ').toLowerCase();
    if (words.every(hay.contains)) list.add(e);
  }
  list.sort((a, b) => b.time.compareTo(a.time));
  return list;
}
