/// A date from a family tree. Old records often know only the year, or the
/// month and year, so every part is optional except the year.
class GDate {
  final int year;
  final int? month; // 1-12
  final int? day;

  /// An estimate ("about 1850"), shown with "~".
  final bool approx;

  const GDate(this.year, {this.month, this.day, this.approx = false});

  bool get hasDayMonth => month != null && day != null;

  /// For sorting: unknown month/day count as the start of the year/month.
  DateTime get asDateTime => DateTime(year, month ?? 1, day ?? 1);

  @override
  String toString() {
    final prefix = approx ? '~' : '';
    if (month == null) return '$prefix$year';
    if (day == null) return '$prefix${_months[month! - 1]} $year';
    return '$prefix$day ${_months[month! - 1]} $year';
  }
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Whole years between two dates. If a month or day is unknown, it counts
/// as a plain difference of years (like MyHeritage does).
int yearsBetween(GDate from, GDate to) {
  var years = to.year - from.year;
  if (from.month != null && to.month != null) {
    final fm = from.month!, tm = to.month!;
    if (tm < fm || (tm == fm && (to.day ?? 31) < (from.day ?? 1))) years--;
  }
  return years;
}

enum Sex { male, female, unknown }

class Person {
  final String id;
  String name = '';
  Sex sex = Sex.unknown;
  GDate? birth;
  String? birthPlace;
  GDate? death;
  String? deathPlace;

  /// Marked as passed away, even without a date.
  bool deathRecorded = false;
  String notes = '';
  String? photo; // URL of the profile photo
  String? race; // e.g. Melayu
  String? ethnic; // suku / keturunan, e.g. Minangkabau
  String? religion; // agama, e.g. Islam
  String? occupation; // pekerjaan, e.g. Guru
  String? education; // highest, e.g. SPM, Diploma

  final List<String> parentFamilies = []; // families where a child
  final List<String> ownFamilies = []; // families where a parent/spouse

  Person(this.id);

  bool get isMale => sex == Sex.male;
  bool get isFemale => sex == Sex.female;

  /// Dead if the tree says so, or if born more than 110 years ago.
  bool isDeceased(DateTime now) =>
      deathRecorded ||
      death != null ||
      (birth != null && now.year - birth!.year > 110);

  /// Age today (living) or age at death. Null when dates are missing.
  int? age(DateTime now) {
    final b = birth;
    if (b == null) return null;
    if (death != null) return yearsBetween(b, death!);
    if (isDeceased(now)) return null;
    return yearsBetween(b, GDate(now.year, month: now.month, day: now.day));
  }

  /// "1907 – 1983", "b. 1951", or "" when nothing is known.
  String get lifeSpan {
    final b = birth?.year.toString() ?? '';
    final d = death?.year.toString() ?? (deathRecorded ? '†' : '');
    if (b.isEmpty && d.isEmpty) return '';
    if (d.isEmpty) return b;
    if (b.isEmpty) return d == '†' ? d : '? – $d';
    return '$b – $d';
  }
}

class Family {
  final String id;
  String? husband;
  String? wife;
  final List<String> children = [];
  GDate? marriage;
  String? marriagePlace;
  bool divorced = false;

  Family(this.id);

  Iterable<String> get spouses => [?husband, ?wife];
}

/// The whole tree: people and families, linked by id.
class FamilyTree {
  final Map<String, Person> people;
  final Map<String, Family> families;

  FamilyTree(this.people, this.families);

  bool get isEmpty => people.isEmpty;

  Person? person(String? id) => id == null ? null : people[id];

  List<Person> parentsOf(Person p) => [
    for (final f in p.parentFamilies)
      for (final id in families[f]?.spouses ?? const <String>[]) ?people[id],
  ];

  Person? fatherOf(Person p) {
    for (final f in p.parentFamilies) {
      final h = person(families[f]?.husband);
      if (h != null) return h;
    }
    return null;
  }

  Person? motherOf(Person p) {
    for (final f in p.parentFamilies) {
      final w = person(families[f]?.wife);
      if (w != null) return w;
    }
    return null;
  }

  List<Person> spousesOf(Person p) => [
    for (final f in p.ownFamilies)
      for (final id in families[f]?.spouses ?? const <String>[])
        if (id != p.id) ?people[id],
  ];

  List<Person> childrenOf(Person p) {
    final kids = [
      for (final f in p.ownFamilies)
        for (final id in families[f]?.children ?? const <String>[]) ?people[id],
    ];
    kids.sort(byBirth);
    return kids;
  }

  List<Person> siblingsOf(Person p) {
    final seen = <String>{p.id};
    final out = <Person>[];
    for (final f in p.parentFamilies) {
      for (final id in families[f]?.children ?? const <String>[]) {
        if (seen.add(id)) out.add(people[id]!);
      }
    }
    out.sort(byBirth);
    return out;
  }
}

/// Oldest first; people without a birth year go last.
int byBirth(Person a, Person b) {
  final x = a.birth, y = b.birth;
  if (x == null && y == null) return a.name.compareTo(b.name);
  if (x == null) return 1;
  if (y == null) return -1;
  return x.asDateTime.compareTo(y.asDateTime);
}
