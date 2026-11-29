import 'package:akarapps/features/keluarga/data/sample_gedcom.dart';
import 'package:akarapps/features/keluarga/logic/family_stats.dart';
import 'package:akarapps/features/keluarga/logic/gedcom_parser.dart';
import 'package:akarapps/features/keluarga/logic/relations.dart';
import 'package:akarapps/features/keluarga/logic/upcoming.dart';
import 'package:akarapps/features/keluarga/models/family_tree.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final tree = parseGedcom(sampleGedcom);
  final now = DateTime(2026, 11, 29);
  Person byName(String start) =>
      tree.people.values.firstWhere((p) => p.name.startsWith(start));

  test('reads people, families and dates', () {
    expect(tree.people.length, 9);
    expect(tree.families.length, 3);
    final amir = byName('Amir');
    expect(amir.name, 'Amir bin Hassan');
    expect(amir.isMale, isTrue);
    expect(amir.birth.toString(), '14 Mar 1985');
    expect(amir.birthPlace, 'Kuala Lumpur, Malaysia');
    expect(tree.fatherOf(amir)!.name, 'Hassan bin Yusof');
    expect(tree.motherOf(amir)!.name, 'Salmah binti Daud');
    expect(tree.siblingsOf(amir).map((p) => p.name), [
      'Aisyah binti Hassan',
      'Hakim bin Hassan',
    ]);
    expect(byName('Daud').isDeceased(now), isTrue); // "1 DEAT Y", no date
    expect(byName('Mariam').birth!.approx, isTrue);
  });

  test('date formats', () {
    expect(parseGDate('MAR 1951').toString(), 'Mar 1951');
    expect(parseGDate('1907').toString(), '1907');
    expect(parseGDate('BET 1900 AND 1910')!.year, 1900);
    expect(parseGDate('unknown'), isNull);
    expect(
      yearsBetween(parseGDate('23 OCT 1982')!, parseGDate('22 OCT 2026')!),
      43,
    );
    expect(
      yearsBetween(parseGDate('23 OCT 1982')!, parseGDate('23 OCT 2026')!),
      44,
    );
  });

  test('relations from me', () {
    final links = linksFrom(tree, defaultMe(tree)!);
    String rel(String name) {
      final p = byName(name);
      return relationName(
        links[p.id]!,
        p.sex,
        olderThanMe: p.birth!.asDateTime.isBefore(
          byName('Amir').birth!.asDateTime,
        ),
      );
    }

    expect(rel('Hassan'), 'Father');
    expect(rel('Zainab'), 'Grandmother');
    expect(rel('Aisyah'), 'Older sister');
    expect(rel('Hakim'), 'Younger brother');
    expect(links[byName('Daud').id]!.generation, 2);
  });

  test('stats', () {
    final s = FamilyStats(tree, defaultMe(tree)!, now: now);
    expect(s.male, 5);
    expect(s.female, 4);
    expect(s.deceased, 4);
    expect(s.ancestorCount, 6);
    expect(s.lifespans.first.value, 76); // Zainab 1925-2001
    expect(s.birthCountries().first, (label: 'Malaysia', count: 3));
    expect(guessCountry('Talu Sumatra'), 'Indonesia');
    expect(guessCountry('Batu 5 Gombak, Setapak K.Lumpur'), 'Malaysia');
    expect(s.siblingSpreads.single.value, 8); // 1982 -> 1990
    expect(s.marriageLengths.first.value, 46); // 1980 -> today
  });

  test('upcoming birthdays and anniversaries', () {
    final u = upcomingDates(tree, now);
    expect(u.first.person.name, 'Salmah binti Daud'); // 9 Dec
    expect(u.first.daysFrom(now), 10);
    expect(u.first.years, 68);
    expect(u.any((x) => x.isAnniversary), isTrue);
  });
}
