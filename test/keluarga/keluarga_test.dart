import 'package:akarapps/features/keluarga/logic/family_stats.dart';
import 'package:akarapps/features/keluarga/logic/relations.dart';
import 'package:akarapps/features/keluarga/logic/upcoming.dart';
import 'package:akarapps/features/keluarga/models/family_tree.dart';
import 'package:akarapps/features/keluarga/models/records.dart';
import 'package:akarapps/features/keluarga/services/keluarga_store.dart';
import 'package:akarapps/features/keluarga/services/keluarga_widget_sync.dart';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A made-up family, as saved records.
List<Rec> sampleRecords() {
  Rec p(
    String id,
    String name,
    String sex,
    String? birth, {
    String? father,
    String? mother,
    String? death,
    String? place,
    bool deceased = false,
  }) => Rec('person', {
    'id': id,
    'name': name,
    'sex': sex,
    'birth': ?birth,
    'birthPlace': ?place,
    'death': ?death,
    'deceased': deceased,
    'father': ?father,
    'mother': ?mother,
  });
  Rec c(String id, String a, String b, [String? married]) =>
      Rec('couple', {'id': id, 'a': a, 'b': b, 'married': ?married});
  return [
    p(
      'me',
      'Amir bin Hassan',
      'm',
      '1985-03-14',
      father: 'dad',
      mother: 'mum',
      place: 'Kuala Lumpur',
    ),
    p(
      'dad',
      'Hassan bin Yusof',
      'm',
      '1955-06-02',
      father: 'gpa',
      mother: 'gma',
      place: 'Ipoh, Perak',
    ),
    p(
      'mum',
      'Salmah binti Daud',
      'f',
      '1958-12-09',
      father: 'daud',
      place: 'Georgetown, Penang',
    ),
    p(
      'sis',
      'Aisyah binti Hassan',
      'f',
      '1982-01-21',
      father: 'dad',
      mother: 'mum',
    ),
    p(
      'bro',
      'Hakim bin Hassan',
      'm',
      '1990-08-30',
      father: 'dad',
      mother: 'mum',
    ),
    p(
      'gpa',
      'Yusof bin Ahmad',
      'm',
      '1920',
      death: '1990',
      place: 'Padang, Sumatra',
    ),
    p('gma', 'Zainab binti Musa', 'f', '1925', death: '2001'),
    p('daud', 'Daud bin Ismail', 'm', null, deceased: true),
    c('c1', 'mum', 'dad', '1980-05-05'), // order does not matter
    c('c2', 'gpa', 'gma', '1950'),
  ];
}

void main() {
  final tree = buildTree(sampleRecords());
  final now = DateTime(2026, 11, 29);

  test('builds families from couples and parent links', () {
    expect(tree.people.length, 8);
    final me = tree.person('me')!;
    expect(me.birth.toString(), '14 Mar 1985');
    expect(tree.fatherOf(me)!.name, 'Hassan bin Yusof');
    expect(tree.motherOf(me)!.name, 'Salmah binti Daud');
    expect(tree.siblingsOf(me).map((p) => p.id), ['sis', 'bro']);
    expect(tree.spousesOf(tree.person('dad')!).single.id, 'mum');
    // Only a father known: a family is made for him.
    expect(tree.fatherOf(tree.person('mum')!)!.id, 'daud');
    expect(tree.person('daud')!.isDeceased(now), isTrue);
    final c1 = tree.families['c1']!;
    expect((c1.husband, c1.wife), ('dad', 'mum'));
  });

  test('deleted records and broken links are ignored', () {
    final recs = sampleRecords()
      ..add(Rec('person', {'id': 'bro', 'deleted': true}))
      ..add(Rec('person', {'id': 'x', 'name': 'X', 'father': 'nobody'}));
    // Later record with the same id replaces the earlier one.
    final byKey = {for (final r in recs) r.key: r};
    final t = buildTree(byKey.values);
    expect(t.person('bro'), isNull);
    expect(t.parentsOf(t.person('x')!), isEmpty);
  });

  test('typed dates', () {
    expect(parseDateInput('23/10/1982').toString(), '23 Oct 1982');
    expect(parseDateInput('10/1982').toString(), 'Oct 1982');
    expect(parseDateInput('1907').toString(), '1907');
    expect(parseDateInput('~1850')!.approx, isTrue);
    expect(parseDateInput('  '), isNull);
    expect(() => parseDateInput('31/2/2000'), throwsFormatException);
    expect(() => parseDateInput('abc'), throwsFormatException);
    final d = parseDateInput('~5/3/1950');
    expect(dateInputText(dateFromText(dateToText(d))), '~5/3/1950');
    expect(
      yearsBetween(
        parseDateInput('23/10/1982')!,
        parseDateInput('22/10/2026')!,
      ),
      43,
    );
  });

  test('relations from me', () {
    final links = linksFrom(tree, 'me');
    String rel(String id) {
      final p = tree.person(id)!;
      return relationName(
        links[id]!,
        p.sex,
        olderThanMe: p.birth?.asDateTime.isBefore(
          tree.person('me')!.birth!.asDateTime,
        ),
      );
    }

    expect(rel('dad'), 'Father');
    expect(rel('gma'), 'Grandmother');
    expect(rel('sis'), 'Older sister');
    expect(rel('bro'), 'Younger brother');
    expect(links['daud']!.generation, 2);
  });

  test('race and ethnic group', () {
    final t = buildTree([
      Rec('person', {
        'id': 'a',
        'name': 'A',
        'race': 'Melayu',
        'ethnic': 'Minangkabau',
      }),
      Rec('person', {
        'id': 'b',
        'name': 'B',
        'race': 'Melayu',
        'ethnic': 'Jawa',
        'religion': 'Islam',
        'occupation': 'Guru',
        'education': 'SPM',
      }),
      Rec('person', {'id': 'c', 'name': 'C'}),
    ]);
    final s = FamilyStats(t, 'a', now: now);
    expect(t.person('a')!.ethnic, 'Minangkabau');
    expect(s.races, [(label: 'Melayu', count: 2)]);
    expect(s.ethnics.length, 2);
    expect(s.religions, [(label: 'Islam', count: 1)]);
    expect(t.person('b')!.occupation, 'Guru');
    expect(s.occupations.single.label, 'Guru');
    expect(t.person('b')!.education, 'SPM');
    expect(s.educations.single.label, 'SPM');
  });

  test('stats', () {
    final s = FamilyStats(tree, 'me', now: now);
    expect(s.male, 5);
    expect(s.female, 3);
    expect(s.deceased, 3);
    expect(s.ancestorCount, 5);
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

  test('store: edits are pending, newer cloud copies win', () async {
    SharedPreferences.setMockInitialValues({});
    final store = KeluargaStore.instance;
    await store.open('t1', 'Test', 'owner');
    await store.put('person', {'id': 'a', 'name': 'Ali', 'sex': 'm'});
    await store.put('person', {'id': 'b', 'name': 'Ina', 'sex': 'f'});
    await store.ensureCouple('a', 'b');
    await store.ensureCouple('b', 'a'); // no duplicate
    await store.put('person', {'id': 'm2', 'name': 'Abu', 'sex': 'm'});
    await store.ensureCouple('a', 'm2'); // same gender: refused
    await store.remove('person', 'm2');
    expect(store.records.values.where((r) => r.kind == 'couple').length, 1);
    expect(store.pending.length, 4);
    expect(store.meId, 'a'); // first person
    final later = DateTime.now().millisecondsSinceEpoch + 60000;

    // Cloud has an older Ali: ours stays. A newer Ina: theirs wins.
    store.applyRemote([
      Rec('person', {'id': 'a', 'name': 'Old', 'updated': 1}),
      Rec('person', {'id': 'b', 'name': 'Ina Bt Ali', 'updated': later}),
    ]);
    expect(store.tree.person('a')!.name, 'Ali');
    expect(store.tree.person('b')!.name, 'Ina Bt Ali');
    expect(store.pending, isNot(contains('person:b')));

    await store.removePerson('b');
    expect(store.tree.person('b'), isNull);
    expect(store.tree.spousesOf(store.tree.person('a')!), isEmpty);

    // Saved and read back.
    await store.open('t1', 'Test', 'owner');
    expect(store.tree.person('a')!.name, 'Ali');
    expect(store.pending, contains('person:a'));
  });

  test('widget JSON: soonest first, with dates for the countdown', () {
    final j = jsonDecode(KeluargaWidgetSync.buildJson(tree, now)) as Map;
    final events = (j['events'] as List).cast<Map>();
    expect(events.first, {
      'date': '2026-12-09',
      'name': 'Salmah binti Daud',
      'years': 68,
      'kind': 'birthday',
    });
    final anniv = events.firstWhere((e) => e['kind'] == 'anniversary');
    expect(anniv['name'], 'Hassan & Salmah');
    expect(anniv['date'], '2027-05-05');
    expect(j['inDays'], 'In %d days');
  });
}
