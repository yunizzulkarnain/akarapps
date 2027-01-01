import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../../../app/look.dart';
import '../logic/family_stats.dart';
import '../logic/relations.dart';
import '../models/family_tree.dart';
import '../services/keluarga_store.dart';
import 'common.dart';
import 'person_sheet.dart';

/// Family statistics in six tabs, like MyHeritage's "Family statistics".
class StatsView extends StatelessWidget {
  final void Function(Person) onShowInTree;
  const StatsView({super.key, required this.onShowInTree});

  @override
  Widget build(BuildContext context) {
    final store = KeluargaStore.instance;
    final s = FamilyStats(store.tree, store.meId!);
    final tabs = <(String, List<Widget> Function())>[
      (tr('Overview', 'Ringkasan'), () => _overview(context, s)),
      (tr('Ages', 'Umur'), () => _ages(context, s)),
      (tr('Births', 'Kelahiran'), () => _births(context, s)),
      (tr('Places', 'Tempat'), () => _places(context, s)),
      (tr('Marriages', 'Perkahwinan'), () => _marriages(context, s)),
      (tr('Children', 'Anak'), () => _children(context, s)),
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Column(
        children: [
          _tabBar(context, [for (final t in tabs) t.$1]),
          Expanded(
            child: TabBarView(
              children: [
                for (final t in tabs)
                  ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                    children: t.$2(),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The section tabs. Slate: pills in a sunk track, like AkarCash.
  /// Wood: a normal underlined tab bar.
  Widget _tabBar(BuildContext context, List<String> names) {
    final look = AppLook.of(context);
    final theme = Theme.of(context);
    final bar = TabBar(
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      dividerColor: look.pillTabs ? Colors.transparent : null,
      indicatorSize: look.pillTabs ? TabBarIndicatorSize.tab : null,
      indicator: look.pillTabs
          ? BoxDecoration(
              color: look.pillFill,
              borderRadius: BorderRadius.circular(999),
            )
          : null,
      labelColor: look.pillTabs ? look.pillText : null,
      unselectedLabelColor: look.pillTabs ? theme.colorScheme.onSurface : null,
      splashBorderRadius: BorderRadius.circular(999),
      tabs: [
        for (final n in names) Tab(height: look.pillTabs ? 38 : null, text: n),
      ],
    );
    if (!look.pillTabs) return bar;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: look.sunkEdge),
      ),
      child: CustomPaint(
        foregroundPainter: const InsetShadowPainter(radius: 999),
        child: bar,
      ),
    );
  }

  // ---- Tabs --------------------------------------------------------------

  List<Widget> _overview(BuildContext context, FamilyStats s) {
    final st = s.status;
    final n = s.people.length;
    String gen(int g) => switch (g) {
      0 => tr('Same generation as you', 'Sama generasi dengan anda'),
      > 0 => tr(
        '$g generation${g > 1 ? 's' : ''} above you',
        '$g generasi di atas anda',
      ),
      _ => tr(
        '${-g} generation${g < -1 ? 's' : ''} below you',
        '${-g} generasi di bawah anda',
      ),
    };
    return [
      if (AppLook.of(context).rings && n > 0)
        _RingSummary([
          (s.living / n, '${s.living}', tr('Living', 'Masih hidup')),
          (st.married / n, '${st.married}', tr('Married', 'Berkahwin')),
          (
            s.bloodCount / n,
            '${s.bloodCount}',
            tr('Blood kin', 'Darah daging'),
          ),
        ]),
      _Card(
        title: tr('Gender', 'Jantina'),
        subtitle: _people(n),
        children: [
          _Bars(
            [
              (label: tr('Male', 'Lelaki'), count: s.male),
              (label: tr('Female', 'Perempuan'), count: s.female),
            ],
            colors: const [maleColor, femaleColor],
          ),
        ],
      ),
      _Card(
        title: tr('Living vs deceased', 'Masih hidup vs meninggal'),
        subtitle: _people(n),
        children: [
          _Bars([
            (label: tr('Living', 'Masih hidup'), count: s.living),
            (label: tr('Deceased', 'Meninggal dunia'), count: s.deceased),
          ]),
        ],
      ),
      _Card(
        title: tr('Race', 'Bangsa'),
        subtitle: _people(
          s.races.fold(0, (a, b) => a + b.count),
          tr('with race', 'dengan bangsa'),
        ),
        children: [_Bars(s.races, palette: true)],
      ),
      _Card(
        title: tr('Ethnic group', 'Suku / keturunan'),
        subtitle: _people(
          s.ethnics.fold(0, (a, b) => a + b.count),
          tr('with ethnic group', 'dengan suku'),
        ),
        children: [_Bars(s.ethnics, palette: true)],
      ),
      _Card(
        title: tr('Religion', 'Agama'),
        subtitle: _people(
          s.religions.fold(0, (a, b) => a + b.count),
          tr('with religion', 'dengan agama'),
        ),
        children: [_Bars(s.religions, palette: true)],
      ),
      _Card(
        title: tr('Education', 'Pendidikan'),
        subtitle: _people(
          s.educations.fold(0, (a, b) => a + b.count),
          tr('with education', 'dengan pendidikan'),
        ),
        children: [_Bars(s.educations, palette: true)],
      ),
      _Card(
        title: tr('Occupation', 'Pekerjaan'),
        subtitle: _people(
          s.occupations.fold(0, (a, b) => a + b.count),
          tr('with occupation', 'dengan pekerjaan'),
        ),
        children: [_Bars(s.occupations.take(10).toList(), palette: true)],
      ),
      _Card(
        title: tr('Relationship status', 'Status perkahwinan'),
        subtitle: _people(n),
        children: [
          _Bars([
            (label: tr('Married', 'Berkahwin'), count: st.married),
            (label: tr('Single', 'Bujang'), count: st.single),
            (label: tr('Widowed', 'Balu/Duda'), count: st.widowed),
            (label: tr('Divorced', 'Bercerai'), count: st.divorced),
          ]),
        ],
      ),
      _Card(
        title: tr('How they are related to you', 'Kaitan dengan anda'),
        children: [
          _Bars([
            (label: tr('Everyone', 'Semua'), count: n),
            (label: tr('Related to you', 'Ada kaitan'), count: s.relatedCount),
            (
              label: tr('Blood relatives', 'Pertalian darah'),
              count: s.bloodCount,
            ),
            (
              label: tr('Your ancestors', 'Nenek moyang anda'),
              count: s.ancestorCount,
            ),
          ]),
        ],
      ),
      _Card(
        title: tr('Generations', 'Generasi'),
        children: [
          _Bars([
            for (final e in s.generations.entries)
              (label: gen(e.key), count: e.value),
          ]),
        ],
      ),
    ];
  }

  List<Widget> _ages(BuildContext context, FamilyStats s) {
    final living = s.oldestLiving;
    String years(int n) => tr('$n years', '$n tahun');
    final avgM = s.avgLifespan(Sex.male), avgF = s.avgLifespan(Sex.female);
    final lives = s.lifespans;
    return [
      _Card(
        title: tr('Age groups', 'Kumpulan umur'),
        subtitle: tr(
          '${living.length} living people with birth date',
          '${living.length} orang hidup dengan tarikh lahir',
        ),
        children: [_Bars(s.ageGroups)],
      ),
      _Card(
        title: tr('Oldest living', 'Paling tua (masih hidup)'),
        children: [
          for (final p in _bySex(living))
            _PickTile(p.person, years(p.value), onShowInTree, s.links),
        ],
      ),
      _Card(
        title: tr('Youngest', 'Paling muda'),
        children: [
          for (final p in _bySex(s.youngestLiving))
            _PickTile(p.person, years(p.value), onShowInTree, s.links),
        ],
      ),
      _Card(
        title: tr('Average life span', 'Purata umur hidup'),
        subtitle: tr(
          '${lives.length} people with birth and death year',
          '${lives.length} orang dengan tahun lahir dan meninggal',
        ),
        children: [
          _BigNumbers([
            (tr('Men', 'Lelaki'), avgM?.round().toString() ?? '–', maleColor),
            (
              tr('Women', 'Perempuan'),
              avgF?.round().toString() ?? '–',
              femaleColor,
            ),
          ]),
        ],
      ),
      _Card(
        title: tr('Lived the longest', 'Paling lama hidup'),
        children: [
          for (final p in _bySex(lives))
            _PickTile(
              p.person,
              tr('Died at ${p.value}', 'Meninggal pada umur ${p.value}'),
              onShowInTree,
              s.links,
            ),
        ],
      ),
      _Card(
        title: tr('Lived the shortest', 'Paling singkat hidup'),
        children: [
          for (final p in _bySex(lives.reversed.toList()))
            _PickTile(
              p.person,
              tr('Died at ${p.value}', 'Meninggal pada umur ${p.value}'),
              onShowInTree,
              s.links,
            ),
        ],
      ),
    ];
  }

  List<Widget> _births(BuildContext context, FamilyStats s) {
    final months = s.birthMonths;
    final withMonth = months.fold(0, (a, b) => a + b);
    final decades = s.birthDecades;
    return [
      _Card(
        title: tr('Birth months', 'Bulan lahir'),
        subtitle: _people(
          withMonth,
          tr('with birth month', 'dengan bulan lahir'),
        ),
        children: [
          _Bars([
            for (var m = 1; m <= 12; m++)
              (label: monthName(m), count: months[m - 1]),
          ]),
        ],
      ),
      _Card(
        title: tr('Born per decade', 'Lahir mengikut dekad'),
        subtitle: _people(
          decades.fold(0, (a, b) => a + b.count),
          tr('with birth year', 'dengan tahun lahir'),
        ),
        children: [_Bars(decades)],
      ),
    ];
  }

  List<Widget> _places(BuildContext context, FamilyStats s) {
    final births = s.birthCountries(), deaths = s.deathCountries();
    int sum(List<Bar> b) => b.fold(0, (a, x) => a + x.count);
    return [
      _Card(
        title: tr('Places of birth', 'Tempat lahir'),
        subtitle: _people(
          sum(births),
          tr('with birth place', 'dengan tempat lahir'),
        ),
        children: [_Bars(births, palette: true)],
      ),
      _Card(
        title: tr('Places of death', 'Tempat meninggal'),
        subtitle: _people(
          sum(deaths),
          tr('with death place', 'dengan tempat meninggal'),
        ),
        children: [_Bars(deaths, palette: true)],
      ),
      Padding(
        padding: const EdgeInsets.all(8),
        child: Text(
          tr(
            'Countries are guessed from the place names.',
            'Negara diteka daripada nama tempat.',
          ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ];
  }

  List<Widget> _marriages(BuildContext context, FamilyStats s) {
    final men = s.marriageAges(Sex.male), women = s.marriageAges(Sex.female);
    final lengths = s.marriageLengths;
    final gaps = s.spouseAgeGaps;
    String couple(Pick p) => '${p.person.name} & ${p.other!.name}';
    return [
      _Card(
        title: tr('Age when married', 'Umur ketika berkahwin'),
        subtitle: tr('Needs a marriage year', 'Perlu tahun perkahwinan'),
        children: [
          _BigNumbers([
            (
              tr('Men', 'Lelaki'),
              average(men.map((p) => p.value))?.round().toString() ?? '–',
              maleColor,
            ),
            (
              tr('Women', 'Perempuan'),
              average(women.map((p) => p.value))?.round().toString() ?? '–',
              femaleColor,
            ),
          ]),
          for (final p in [...men.take(3), ...women.take(3)])
            _PickTile(
              p.person,
              tr('Married at ${p.value}', 'Berkahwin pada umur ${p.value}'),
              onShowInTree,
              s.links,
            ),
        ],
      ),
      _Card(
        title: tr('Longest marriage', 'Perkahwinan paling lama'),
        children: [
          if (lengths.isEmpty) _none(),
          for (final p in lengths.take(3))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.favorite_border),
              title: Text(couple(p)),
              subtitle: Text(tr('${p.value} years', '${p.value} tahun')),
            ),
        ],
      ),
      _Card(
        title: tr('Age gap between spouses', 'Beza umur suami isteri'),
        subtitle: gaps.isEmpty
            ? null
            : tr(
                'Average ${average(gaps.map((g) => g.value.abs()))!.round()} years',
                'Purata ${average(gaps.map((g) => g.value.abs()))!.round()} tahun',
              ),
        children: [
          if (gaps.isEmpty) _none(),
          for (final p in gaps.take(5))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.compare_arrows),
              title: Text(couple(p)),
              subtitle: Text(
                p.value == 0
                    ? tr('Same age', 'Sebaya')
                    : p.value > 0
                    ? tr(
                        'Husband ${p.value} years older',
                        'Suami ${p.value} tahun lebih tua',
                      )
                    : tr(
                        'Wife ${-p.value} years older',
                        'Isteri ${-p.value} tahun lebih tua',
                      ),
              ),
            ),
        ],
      ),
    ];
  }

  List<Widget> _children(BuildContext context, FamilyStats s) {
    final fams = s.familiesByChildren;
    final counts = [for (final f in fams) f.children.length];
    final maxKids = counts.isEmpty ? 0 : counts.reduce(math.max);
    final dads = s.parentAges(Sex.male), mums = s.parentAges(Sex.female);
    final spreads = s.siblingSpreads;
    final tree = s.tree;
    String parents(Family f) =>
        f.spouses.map((id) => tree.person(id)!.name).join(' & ');
    return [
      _Card(
        title: tr('Children per family', 'Bilangan anak sekeluarga'),
        subtitle: tr(
          '${fams.length} families · average ${(average(counts) ?? 0).toStringAsFixed(1)}',
          '${fams.length} keluarga · purata ${(average(counts) ?? 0).toStringAsFixed(1)}',
        ),
        children: [
          _Bars([
            for (var k = 0; k <= maxKids; k++)
              (
                label: tr('$k children', '$k anak'),
                count: counts.where((c) => c == k).length,
              ),
          ]),
        ],
      ),
      _Card(
        title: tr('Most children', 'Paling ramai anak'),
        children: [
          for (final f in fams.take(3))
            if (f.children.isNotEmpty)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(child: Text('${f.children.length}')),
                title: Text(parents(f)),
                subtitle: Text(
                  f.children.map((id) => tree.person(id)!.name).join(', '),
                ),
              ),
        ],
      ),
      _Card(
        title: tr('Age when having children', 'Umur ketika dapat anak'),
        children: [
          _BigNumbers([
            (
              tr('Fathers', 'Bapa'),
              average(dads.map((p) => p.value))?.round().toString() ?? '–',
              maleColor,
            ),
            (
              tr('Mothers', 'Ibu'),
              average(mums.map((p) => p.value))?.round().toString() ?? '–',
              femaleColor,
            ),
          ]),
          for (final list in [dads, mums])
            if (list.isNotEmpty) ...[
              _PickTile(
                list.first.person,
                tr(
                  'Oldest: ${list.first.value} (${list.first.other!.name})',
                  'Paling tua: ${list.first.value} (${list.first.other!.name})',
                ),
                onShowInTree,
                s.links,
              ),
              _PickTile(
                list.last.person,
                tr(
                  'Youngest: ${list.last.value} (${list.last.other!.name})',
                  'Paling muda: ${list.last.value} (${list.last.other!.name})',
                ),
                onShowInTree,
                s.links,
              ),
            ],
        ],
      ),
      _Card(
        title: tr('Oldest to youngest child', 'Anak sulung ke bongsu'),
        children: [
          if (spreads.isEmpty) _none(),
          for (final p in spreads.take(3))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.swap_vert),
              title: Text('${p.person.name} → ${p.other!.name}'),
              subtitle: Text(
                tr('${p.value} years apart', 'Jarak ${p.value} tahun'),
              ),
            ),
        ],
      ),
    ];
  }

  // ---- Helpers -----------------------------------------------------------

  /// The first man and first woman in a ranked list.
  static List<Pick> _bySex(List<Pick> ranked) => [
    for (final sex in [Sex.male, Sex.female])
      ...ranked.where((p) => p.person.sex == sex).take(1),
  ];

  static String _people(int n, [String? what]) => tr(
    '$n people${what == null ? '' : ' $what'}',
    '$n orang${what == null ? '' : ' $what'}',
  );

  static Widget _none() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(tr('No data yet', 'Tiada data lagi')),
  );
}

class _Card extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> children;
  const _Card({required this.title, this.subtitle, required this.children});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SunkCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            if (subtitle != null)
              Text(subtitle!, style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            if (children.isEmpty)
              Text(tr('No data yet', 'Tiada data lagi'))
            else
              ...children,
          ],
        ),
      ),
    );
  }
}

/// Labelled bars, each as long as its share of the biggest count.
class _Bars extends StatelessWidget {
  final List<Bar> bars;
  final List<Color>? colors;

  /// Give each bar its own colour (purple, coral, orange, green...) for
  /// lists of kinds, like races; one colour suits counts by age or year.
  final bool palette;
  const _Bars(this.bars, {this.colors, this.palette = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final look = AppLook.of(context);
    if (bars.isEmpty) return Text(tr('No data yet', 'Tiada data lagi'));
    final top = bars.map((b) => b.count).fold(0, math.max);
    final cycle = [
      theme.colorScheme.primary,
      theme.colorScheme.secondary,
      theme.colorScheme.tertiary,
      look.income,
    ];
    Color colorOf(int i) =>
        colors?[i % colors!.length] ??
        (palette ? cycle[i % cycle.length] : theme.colorScheme.primary);
    return Column(
      children: [
        for (var i = 0; i < bars.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        bars[i].label,
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    // The count in a small pill, like AkarCash's amounts.
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: colorOf(i).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${bars[i].count}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colorOf(i),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: top == 0 ? 0 : bars[i].count / top,
                    minHeight: 8,
                    color: colorOf(i),
                    backgroundColor: look.sunken
                        ? theme.colorScheme.surfaceContainerLowest
                        : theme.colorScheme.surfaceContainerHighest,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Two or three big numbers side by side, e.g. average age for men/women.
/// In the Slate look each sits in its own small sunk tile.
class _BigNumbers extends StatelessWidget {
  final List<(String, String, Color)> items;
  const _BigNumbers(this.items);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final look = AppLook.of(context);
    Widget tile(String label, String value, Color color) {
      final body = Column(
        children: [
          Text(
            value,
            style: theme.textTheme.displaySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            label,
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      );
      if (!look.sunken) return body;
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: look.sunkEdge),
        ),
        child: CustomPaint(
          foregroundPainter: const InsetShadowPainter(radius: 16),
          child: Center(child: body),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          for (final (i, (label, value, color)) in items.indexed) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(child: tile(label, value, color)),
          ],
        ],
      ),
    );
  }
}

/// A row of progress rings (share of everyone), shown at the top of the
/// Overview in the Slate look, like AkarCash's bill rings.
class _RingSummary extends StatelessWidget {
  final List<(double, String, String)> rings; // share, number, caption
  const _RingSummary(this.rings);

  @override
  Widget build(BuildContext context) {
    return SunkCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final (share, number, caption) in rings)
              ProgressRing(
                value: share,
                center: number,
                caption: caption,
                size: 84,
              ),
          ],
        ),
      ),
    );
  }
}

class _PickTile extends StatelessWidget {
  final Person person;
  final String detail;
  final void Function(Person) onShowInTree;
  final Map<String, Link> links;
  const _PickTile(this.person, this.detail, this.onShowInTree, this.links);

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: PersonAvatar(person),
      title: Text(person.name),
      subtitle: Text('${relationOf(person, links)} · $detail'),
      onTap: () => showPerson(context, person, onShowInTree: onShowInTree),
    );
  }
}
