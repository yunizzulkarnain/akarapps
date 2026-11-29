import '../models/family_tree.dart';
import 'relations.dart';

/// One bar in a stats chart: a label and how many people it counts.
typedef Bar = ({String label, int count});

/// A person picked out by a stat ("oldest living", "lived the longest").
typedef Pick = ({Person person, int value, Person? other});

/// Every number the Stats screen shows, worked out once from the tree.
/// Labels are plain keys (years, month numbers, countries); the screen
/// turns them into words.
class FamilyStats {
  final FamilyTree tree;
  final DateTime now;
  final Map<String, Link> links;

  FamilyStats(this.tree, String meId, {DateTime? now})
    : now = now ?? DateTime.now(),
      links = linksFrom(tree, meId);

  List<Person> get people => tree.people.values.toList();

  // ---- Overview ----------------------------------------------------------

  int get male => people.where((p) => p.isMale).length;
  int get female => people.where((p) => p.isFemale).length;
  int get deceased => people.where((p) => p.isDeceased(now)).length;
  int get living => people.length - deceased;

  /// Married / widowed / single / divorced, by each person's latest family.
  ({int married, int widowed, int single, int divorced}) get status {
    var married = 0, widowed = 0, single = 0, divorced = 0;
    for (final p in people) {
      final fams = p.ownFamilies.map((f) => tree.families[f]!).toList();
      final withSpouse = fams.where((f) => f.spouses.length == 2).toList();
      if (withSpouse.isEmpty) {
        single++;
      } else if (withSpouse.last.divorced) {
        divorced++;
      } else {
        final spouse = tree.person(
          withSpouse.last.spouses.firstWhere((id) => id != p.id),
        )!;
        if (spouse.isDeceased(now) && !p.isDeceased(now)) {
          widowed++;
        } else {
          married++;
        }
      }
    }
    return (
      married: married,
      widowed: widowed,
      single: single,
      divorced: divorced,
    );
  }

  int get relatedCount => links.length;
  int get bloodCount => links.values.where((l) => l.blood).length;
  int get ancestorCount => links.values.where((l) => l.ancestor).length;

  /// People per generation compared to me (3 = three generations above).
  Map<int, int> get generations {
    final out = <int, int>{};
    for (final l in links.values) {
      out.update(l.generation, (n) => n + 1, ifAbsent: () => 1);
    }
    return Map.fromEntries(
      out.entries.toList()..sort((a, b) => b.key.compareTo(a.key)),
    );
  }

  // ---- Ages --------------------------------------------------------------

  List<Person> get _livingWithAge =>
      people.where((p) => !p.isDeceased(now) && p.age(now) != null).toList();

  /// Living people per age group: "0-9", ..., "90+".
  List<Bar> get ageGroups {
    final counts = List.filled(10, 0);
    for (final p in _livingWithAge) {
      counts[(p.age(now)! ~/ 10).clamp(0, 9)]++;
    }
    return [
      for (var i = 0; i < 10; i++)
        (label: i == 9 ? '90+' : '${i * 10}-${i * 10 + 9}', count: counts[i]),
    ];
  }

  List<Pick> _ranked(
    Iterable<Person> ps,
    int Function(Person) value, {
    bool desc = true,
  }) {
    final out = [for (final p in ps) (person: p, value: value(p), other: null)];
    out.sort((a, b) => desc ? b.value - a.value : a.value - b.value);
    return out;
  }

  /// Oldest living first.
  List<Pick> get oldestLiving => _ranked(_livingWithAge, (p) => p.age(now)!);

  /// Youngest living first.
  List<Pick> get youngestLiving =>
      _ranked(_livingWithAge, (p) => p.age(now)!, desc: false);

  List<Person> get _withLifespan =>
      people.where((p) => p.birth != null && p.death != null).toList();

  /// Longest life first.
  List<Pick> get lifespans => _ranked(_withLifespan, (p) => p.age(now)!);

  double? avgLifespan(Sex sex) =>
      _avg(_withLifespan.where((p) => p.sex == sex).map((p) => p.age(now)!));

  // ---- Births ------------------------------------------------------------

  /// Count per birth month, index 0 = January.
  List<int> get birthMonths {
    final out = List.filled(12, 0);
    for (final p in people) {
      final m = p.birth?.month;
      if (m != null) out[m - 1]++;
    }
    return out;
  }

  /// Count per decade of birth, oldest first: "1850s", "1900s", ...
  List<Bar> get birthDecades {
    final years = [for (final p in people) ?p.birth?.year];
    if (years.isEmpty) return [];
    years.sort();
    final first = years.first ~/ 10 * 10, last = years.last ~/ 10 * 10;
    return [
      for (var d = first; d <= last; d += 10)
        (label: '${d}s', count: years.where((y) => y ~/ 10 * 10 == d).length),
    ];
  }

  // ---- Race and ethnic group ------------------------------------------

  List<Bar> get races => _counts(people.map((p) => p.race));
  List<Bar> get ethnics => _counts(people.map((p) => p.ethnic));
  List<Bar> get religions => _counts(people.map((p) => p.religion));
  List<Bar> get occupations => _counts(people.map((p) => p.occupation));
  List<Bar> get educations => _counts(people.map((p) => p.education));

  List<Bar> _counts(Iterable<String?> values) {
    final out = <String, int>{};
    for (final v in values) {
      if (v != null) out.update(v, (n) => n + 1, ifAbsent: () => 1);
    }
    return _sortedBars(out);
  }

  // ---- Places ------------------------------------------------------------

  List<Bar> birthCountries() => _countries(people.map((p) => p.birthPlace));
  List<Bar> deathCountries() => _countries(people.map((p) => p.deathPlace));

  List<Bar> _countries(Iterable<String?> places) {
    final out = <String, int>{};
    for (final place in places) {
      if (place == null) continue;
      final c = guessCountry(place);
      out.update(c, (n) => n + 1, ifAbsent: () => 1);
    }
    return _sortedBars(out);
  }

  // ---- Marriages ---------------------------------------------------------

  List<Family> get _couples => tree.families.values
      .where((f) => f.husband != null && f.wife != null)
      .toList();

  /// Age of each spouse when married (needs a marriage year).
  List<Pick> marriageAges(Sex sex) {
    final out = <Pick>[];
    for (final f in _couples) {
      final m = f.marriage;
      if (m == null) continue;
      final me = tree.person(sex == Sex.male ? f.husband : f.wife)!;
      final other = tree.person(sex == Sex.male ? f.wife : f.husband)!;
      if (me.birth == null) continue;
      out.add((person: me, value: yearsBetween(me.birth!, m), other: other));
    }
    out.sort((a, b) => b.value - a.value);
    return out;
  }

  /// Years each marriage lasted (until the first spouse died, a divorce,
  /// or today). Longest first. `person` is the husband, `other` the wife.
  List<Pick> get marriageLengths {
    final out = <Pick>[];
    for (final f in _couples) {
      final m = f.marriage;
      if (m == null || f.divorced) continue;
      final h = tree.person(f.husband)!, w = tree.person(f.wife)!;
      final ends = [?h.death, ?w.death]
        ..sort((a, b) => a.asDateTime.compareTo(b.asDateTime));
      final dead = h.isDeceased(now) || w.isDeceased(now);
      if (dead && ends.isEmpty) continue; // ended, but when is unknown
      final end = ends.isNotEmpty
          ? ends.first
          : GDate(now.year, month: now.month, day: now.day);
      out.add((person: h, value: yearsBetween(m, end), other: w));
    }
    out.sort((a, b) => b.value - a.value);
    return out;
  }

  /// Husband's age minus wife's, per couple with both birth years.
  List<Pick> get spouseAgeGaps {
    final out = <Pick>[];
    for (final f in _couples) {
      final h = tree.person(f.husband)!, w = tree.person(f.wife)!;
      if (h.birth == null || w.birth == null) continue;
      out.add((person: h, value: yearsBetween(h.birth!, w.birth!), other: w));
    }
    out.sort((a, b) => b.value.abs() - a.value.abs());
    return out;
  }

  // ---- Children ----------------------------------------------------------

  /// Families (with at least one parent) and their children, most first.
  List<Family> get familiesByChildren {
    final fams = tree.families.values
        .where((f) => f.spouses.isNotEmpty)
        .toList();
    fams.sort((a, b) => b.children.length - a.children.length);
    return fams;
  }

  /// Age of each parent at each child's birth. Oldest first.
  /// `person` is the parent, `other` the child.
  List<Pick> parentAges(Sex sex) {
    final out = <Pick>[];
    for (final f in tree.families.values) {
      final parent = tree.person(sex == Sex.male ? f.husband : f.wife);
      if (parent?.birth == null) continue;
      for (final c in f.children.map(tree.person)) {
        if (c?.birth == null) continue;
        out.add((
          person: parent!,
          value: yearsBetween(parent.birth!, c!.birth!),
          other: c,
        ));
      }
    }
    out.sort((a, b) => b.value - a.value);
    return out;
  }

  /// Years between the oldest and youngest child, per family with 2+
  /// children with known birth years. `person` oldest, `other` youngest.
  List<Pick> get siblingSpreads {
    final out = <Pick>[];
    for (final f in tree.families.values) {
      final kids = [
        for (final id in f.children)
          if (tree.person(id)!.birth != null) tree.person(id)!,
      ]..sort(byBirth);
      if (kids.length < 2) continue;
      out.add((
        person: kids.first,
        value: yearsBetween(kids.first.birth!, kids.last.birth!),
        other: kids.last,
      ));
    }
    out.sort((a, b) => b.value - a.value);
    return out;
  }
}

double? _avg(Iterable<int> xs) =>
    xs.isEmpty ? null : xs.reduce((a, b) => a + b) / xs.length;

double? average(Iterable<int> xs) => _avg(xs);

List<Bar> _sortedBars(Map<String, int> m) =>
    [for (final e in m.entries) (label: e.key, count: e.value)]
      ..sort((a, b) => b.count - a.count);

/// Best guess of the country in a free-text place. Uses the last part
/// after a comma ("Gombak, Selangor, Malaysia" -> "Malaysia") and knows
/// common Malaysian and Indonesian place names that are often written
/// without a country. Unknown places return their last part as written.
String guessCountry(String place) {
  final lower = place.toLowerCase();
  const hints = {
    'Malaysia': [
      'malaysia',
      'malaya',
      'kuala lumpur',
      'k.lumpur',
      'k. lumpur',
      'selangor',
      'gombak',
      'setapak',
      'penang',
      'pulau pinang',
      'perak',
      'johor',
      'kedah',
      'kelantan',
      'terengganu',
      'pahang',
      'melaka',
      'malacca',
      'negeri sembilan',
      'perlis',
      'sabah',
      'sarawak',
      'putrajaya',
      'labuan',
      'ipoh',
      'klang',
      'seremban',
    ],
    'Indonesia': [
      'indonesia',
      'sumatra',
      'sumatera',
      'jawa',
      'java',
      'padang',
      'pagar ruyung',
      'pagaruyung',
      'batu sangkar',
      'batusangkar',
      'minangkabau',
      'riau',
      'aceh',
      'medan',
      'jakarta',
      'bukittinggi',
    ],
    'Singapore': ['singapore', 'singapura'],
    'Brunei': ['brunei'],
    'Thailand': ['thailand', 'siam', 'pattani'],
  };
  for (final e in hints.entries) {
    if (e.value.any(lower.contains)) return e.key;
  }
  final last = place.split(',').last.trim();
  return last.isEmpty ? place.trim() : last;
}
