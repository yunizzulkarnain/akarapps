import '../models/family_tree.dart';

/// Reads a GEDCOM file (the family tree export of MyHeritage, Ancestry,
/// FamilySearch, ...) into a [FamilyTree].
///
/// GEDCOM is plain text, one fact per line: `level [@id@] TAG [value]`.
/// Level 0 starts a record (a person "INDI" or a family "FAM"); higher
/// levels belong to the line above them. Example:
///
///     0 @I1@ INDI
///     1 NAME Ali /Abu/
///     1 BIRT
///     2 DATE 23 OCT 1982
///     2 PLAC Kuala Lumpur, Malaysia
///     1 FAMC @F1@
///
/// Only the parts AkarKeluarga shows are read; everything else is skipped.
FamilyTree parseGedcom(String text) {
  final people = <String, Person>{};
  final families = <String, Family>{};

  Person? person; // the record being read
  Family? family;
  String? event; // level-1 tag being read: BIRT, DEAT, MARR, DIV
  var nameSet = false;

  for (var raw in text.split(RegExp(r'\r\n|\r|\n'))) {
    raw = raw.replaceFirst('﻿', '').trim(); // BOM at file start
    final m = RegExp(r'^(\d+)\s+(?:(@[^@]+@)\s+)?(\S+)(?:\s(.*))?$')
        .firstMatch(raw);
    if (m == null) continue;
    final level = int.parse(m[1]!);
    final xref = m[2];
    final tag = m[3]!.toUpperCase();
    final value = (m[4] ?? '').trim();

    if (level == 0) {
      person = null;
      family = null;
      event = null;
      if (tag == 'INDI' && xref != null) {
        person = people.putIfAbsent(xref, () => Person(xref));
        nameSet = false;
      } else if (tag == 'FAM' && xref != null) {
        family = families.putIfAbsent(xref, () => Family(xref));
      }
      continue;
    }

    if (level == 1) event = tag;

    final p = person;
    if (p != null) {
      if (level == 1) {
        switch (tag) {
          case 'NAME':
            if (!nameSet) {
              p.name = cleanName(value);
              nameSet = true;
            }
          case 'SEX':
            p.sex = value.startsWith('M')
                ? Sex.male
                : value.startsWith('F')
                ? Sex.female
                : Sex.unknown;
          case 'DEAT':
            p.deathRecorded = true;
          case 'FAMC':
            p.parentFamilies.add(value);
          case 'FAMS':
            p.ownFamilies.add(value);
        }
      } else if (level == 2 && (event == 'BIRT' || event == 'DEAT')) {
        if (tag == 'DATE') {
          final d = parseGDate(value);
          if (event == 'BIRT') {
            p.birth ??= d;
          } else {
            p.death ??= d;
          }
        } else if (tag == 'PLAC' && value.isNotEmpty) {
          if (event == 'BIRT') {
            p.birthPlace ??= value;
          } else {
            p.deathPlace ??= value;
          }
        }
      }
      continue;
    }

    final f = family;
    if (f != null) {
      if (level == 1) {
        switch (tag) {
          case 'HUSB':
            f.husband = value;
          case 'WIFE':
            f.wife = value;
          case 'CHIL':
            f.children.add(value);
          case 'DIV':
            f.divorced = true;
        }
      } else if (level == 2 && event == 'MARR') {
        if (tag == 'DATE') f.marriage ??= parseGDate(value);
        if (tag == 'PLAC' && value.isNotEmpty) f.marriagePlace ??= value;
      }
    }
  }

  // Some files list links on only one side (FAM -> CHIL but no INDI ->
  // FAMC). Fill in the missing side so both directions work.
  for (final f in families.values) {
    for (final id in f.spouses) {
      final p = people[id];
      if (p != null && !p.ownFamilies.contains(f.id)) p.ownFamilies.add(f.id);
    }
    for (final id in f.children) {
      final p = people[id];
      if (p != null && !p.parentFamilies.contains(f.id)) {
        p.parentFamilies.add(f.id);
      }
    }
  }
  // Drop links to people/families that are not in the file.
  for (final f in families.values) {
    if (!people.containsKey(f.husband)) f.husband = null;
    if (!people.containsKey(f.wife)) f.wife = null;
    f.children.removeWhere((id) => !people.containsKey(id));
  }
  for (final p in people.values) {
    p.parentFamilies.removeWhere((id) => !families.containsKey(id));
    p.ownFamilies.removeWhere((id) => !families.containsKey(id));
  }
  return FamilyTree(people, families);
}

/// "Ali /Abu/" -> "Ali Abu". Removes the surname slashes and extra spaces.
String cleanName(String raw) {
  final s = raw.replaceAll('/', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return s.isEmpty ? '?' : s;
}

const _monthTags = {
  'JAN': 1, 'FEB': 2, 'MAR': 3, 'APR': 4, 'MAY': 5, 'JUN': 6, //
  'JUL': 7, 'AUG': 8, 'SEP': 9, 'OCT': 10, 'NOV': 11, 'DEC': 12,
};

/// Reads a GEDCOM date: "23 OCT 1982", "MAR 1951", "1907", "ABT 1850",
/// "BET 1900 AND 1910" (takes the first date). Null if there is no year.
GDate? parseGDate(String raw) {
  final words = raw.toUpperCase().split(RegExp(r'\s+'));
  const approxWords = {'ABT', 'EST', 'CAL', 'BEF', 'AFT', 'BET', 'FROM'};
  final approx = words.any(approxWords.contains);
  int? day, month;
  for (final w in words) {
    if (w == 'AND' || w == 'TO') break; // only the first date of a range
    final mo = _monthTags[w];
    if (mo != null) {
      month = mo;
      continue;
    }
    final n = int.tryParse(w.split('/').first); // "1750/51" -> 1750
    if (n == null) continue;
    if (n > 31 || month != null) {
      return GDate(
        n,
        month: month,
        day: month == null ? null : day,
        approx: approx,
      );
    }
    day = n;
  }
  return null;
}
