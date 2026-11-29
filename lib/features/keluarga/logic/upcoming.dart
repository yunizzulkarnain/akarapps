import '../models/family_tree.dart';

/// A coming birthday or wedding anniversary.
class Upcoming {
  final Person person;
  final Person? spouse; // set for anniversaries
  final DateTime date; // the next time it happens
  final int years; // the age they turn, or years married

  Upcoming(this.person, this.date, this.years, {this.spouse});

  bool get isAnniversary => spouse != null;

  /// Days from [today] (0 = today).
  int daysFrom(DateTime today) =>
      date.difference(DateTime(today.year, today.month, today.day)).inDays;
}

/// Next birthdays of living people and anniversaries of living couples,
/// soonest first. Needs a full day and month.
List<Upcoming> upcomingDates(FamilyTree tree, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  DateTime next(GDate d) {
    var t = DateTime(today.year, d.month!, d.day!);
    if (t.isBefore(today)) t = DateTime(today.year + 1, d.month!, d.day!);
    return t;
  }

  final out = <Upcoming>[];
  for (final p in tree.people.values) {
    final b = p.birth;
    if (b == null || !b.hasDayMonth || p.isDeceased(now)) continue;
    final when = next(b);
    out.add(Upcoming(p, when, when.year - b.year));
  }
  for (final f in tree.families.values) {
    final m = f.marriage;
    final h = tree.person(f.husband), w = tree.person(f.wife);
    if (m == null || !m.hasDayMonth || h == null || w == null) continue;
    if (f.divorced || h.isDeceased(now) || w.isDeceased(now)) continue;
    final when = next(m);
    out.add(Upcoming(h, when, when.year - m.year, spouse: w));
  }
  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
}
