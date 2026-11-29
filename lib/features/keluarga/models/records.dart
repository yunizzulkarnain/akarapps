import 'dart:math';

import 'family_tree.dart';

/// What is saved and synced: one record per person and one per couple.
/// Parents are links on the child ("father", "mother"), so adding a child
/// changes only the child's record. Each record is a JSON map with:
///   id, updated (ms), deleted (bool), plus the fields below.
///
/// person: name, sex ('m'/'f'/''), birth, birthPlace, death, deathPlace,
///         deceased (bool), father, mother (person ids), notes, photo (URL),
///         race, ethnic (suku / keturunan), religion,
///         occupation, education (highest level)
/// couple: a, b (person ids), married, divorced (bool)
///
/// Dates are text: "1982-10-23", "1982-10", "1982", with "~" in front for
/// an estimate ("~1850").
class Rec {
  final String kind; // 'person' | 'couple'
  final Map<String, dynamic> data;
  Rec(this.kind, this.data);

  String get id => data['id'] as String;
  int get updated => data['updated'] as int? ?? 0;
  bool get deleted => data['deleted'] == true;
  String get key => '$kind:$id';

  String? str(String k) {
    final v = data[k];
    return v is String && v.isNotEmpty ? v : null;
  }
}

/// A new random id, e.g. "p-k3j9x2a1b0".
String newId(String prefix) {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final r = Random.secure();
  return '$prefix-${List.generate(10, (_) => chars[r.nextInt(36)]).join()}';
}

String? dateToText(GDate? d) {
  if (d == null) return null;
  final b = StringBuffer(d.approx ? '~' : '')..write(d.year);
  if (d.month != null) b.write('-${d.month.toString().padLeft(2, '0')}');
  if (d.month != null && d.day != null) {
    b.write('-${d.day.toString().padLeft(2, '0')}');
  }
  return b.toString();
}

GDate? dateFromText(String? s) {
  if (s == null || s.isEmpty) return null;
  final approx = s.startsWith('~');
  final parts = s.replaceFirst('~', '').split('-').map(int.tryParse).toList();
  final y = parts.isNotEmpty ? parts[0] : null;
  if (y == null) return null;
  return GDate(
    y,
    month: parts.length > 1 ? parts[1] : null,
    day: parts.length > 2 ? parts[2] : null,
    approx: approx,
  );
}

/// What people type: "23/10/1982", "10/1982", "1982", "~1850".
/// Returns null for empty text; throws [FormatException] if not a date.
GDate? parseDateInput(String text) {
  final t = text.trim();
  if (t.isEmpty) return null;
  final approx = t.startsWith('~');
  final nums = t
      .replaceFirst('~', '')
      .split(RegExp(r'[/.\-\s]+'))
      .where((x) => x.isNotEmpty)
      .map(int.tryParse)
      .toList();
  if (nums.isEmpty || nums.length > 3 || nums.contains(null)) {
    throw const FormatException('bad date');
  }
  final year = nums.last!;
  final month = nums.length >= 2 ? nums[nums.length - 2] : null;
  final day = nums.length == 3 ? nums[0] : null;
  if (year < 1000 || year > 2200) throw const FormatException('bad year');
  if (month != null && (month < 1 || month > 12)) {
    throw const FormatException('bad month');
  }
  if (day != null) {
    final last = DateTime(year, month! + 1, 0).day;
    if (day < 1 || day > last) throw const FormatException('bad day');
  }
  return GDate(year, month: month, day: day, approx: approx);
}

/// The way a date is shown in the date box: "23/10/1982", "~1850".
String dateInputText(GDate? d) {
  if (d == null) return '';
  final p = d.approx ? '~' : '';
  if (d.month == null) return '$p${d.year}';
  if (d.day == null) return '$p${d.month}/${d.year}';
  return '$p${d.day}/${d.month}/${d.year}';
}

/// Builds the [FamilyTree] the screens use from the saved records.
/// Couples become families; children join the family of their two parents
/// (a family is made when the parents have no couple record, e.g. only
/// one parent is known).
FamilyTree buildTree(Iterable<Rec> records) {
  final people = <String, Person>{};
  final families = <String, Family>{};
  final live = records.where((r) => !r.deleted).toList();

  for (final r in live.where((r) => r.kind == 'person')) {
    final p = Person(r.id)
      ..name = r.str('name') ?? '?'
      ..sex = switch (r.str('sex')) {
        'm' => Sex.male,
        'f' => Sex.female,
        _ => Sex.unknown,
      }
      ..birth = dateFromText(r.str('birth'))
      ..birthPlace = r.str('birthPlace')
      ..death = dateFromText(r.str('death'))
      ..deathPlace = r.str('deathPlace')
      ..deathRecorded = r.data['deceased'] == true
      ..notes = r.str('notes') ?? ''
      ..photo = r.str('photo')
      ..race = r.str('race')
      ..ethnic = r.str('ethnic')
      ..religion = r.str('religion')
      ..occupation = r.str('occupation')
      ..education = r.str('education');
    people[p.id] = p;
  }

  String pairKey(String? x, String? y) {
    final l = [x ?? '', y ?? '']..sort();
    return l.join('|');
  }

  final byPair = <String, Family>{};
  void place(Family f, String? x, String? y) {
    // Husband = the man (or the first one if unknown).
    final px = people[x], py = people[y];
    if (px?.isFemale == true || py?.isMale == true) {
      f.husband = py?.id;
      f.wife = px?.id;
    } else {
      f.husband = px?.id;
      f.wife = py?.id;
    }
  }

  for (final r in live.where((r) => r.kind == 'couple')) {
    final a = r.str('a'), b = r.str('b');
    if (!people.containsKey(a) || !people.containsKey(b) || a == b) continue;
    final key = pairKey(a, b);
    if (byPair.containsKey(key)) continue; // one family per pair
    final f = Family(r.id)
      ..marriage = dateFromText(r.str('married'))
      ..divorced = r.data['divorced'] == true;
    place(f, a, b);
    families[f.id] = f;
    byPair[key] = f;
  }

  final personRecs = {
    for (final r in live)
      if (r.kind == 'person') r.id: r,
  };
  for (final p in people.values) {
    final rec = personRecs[p.id]!;
    var father = rec.str('father'), mother = rec.str('mother');
    if (!people.containsKey(father) || father == p.id) father = null;
    if (!people.containsKey(mother) || mother == p.id) mother = null;
    if (father == null && mother == null) continue;
    final key = pairKey(father, mother);
    final f = byPair.putIfAbsent(key, () {
      final made = Family('parents:$key');
      place(made, father, mother);
      families[made.id] = made;
      return made;
    });
    f.children.add(p.id);
  }

  for (final f in families.values) {
    for (final id in f.spouses) {
      people[id]!.ownFamilies.add(f.id);
    }
    for (final id in f.children) {
      people[id]!.parentFamilies.add(f.id);
    }
  }
  return FamilyTree(people, families);
}
