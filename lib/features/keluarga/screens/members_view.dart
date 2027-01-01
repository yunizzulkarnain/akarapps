import 'package:material_ui/material_ui.dart';

import '../../../app/look.dart';

import '../../../app/lang.dart';
import '../logic/relations.dart';
import '../logic/upcoming.dart';
import '../models/family_tree.dart';
import '../services/keluarga_store.dart';
import 'common.dart';
import 'person_sheet.dart';

/// Coming birthdays and anniversaries, then everyone in the tree,
/// closest relatives first. A search box filters by name.
class MembersView extends StatefulWidget {
  final void Function(Person) onShowInTree;
  const MembersView({super.key, required this.onShowInTree});

  @override
  State<MembersView> createState() => _MembersViewState();
}

class _MembersViewState extends State<MembersView> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final store = KeluargaStore.instance;
    final tree = store.tree;
    final now = DateTime.now();
    final links = linksFrom(tree, store.meId!);
    final theme = Theme.of(context);

    final people = tree.people.values
        .where((p) => p.name.toLowerCase().contains(_query.toLowerCase()))
        .toList();
    // Closest first (fewest steps), then by generation, then oldest first.
    people.sort((a, b) {
      final la = links[a.id], lb = links[b.id];
      if (la == null || lb == null) {
        return (la == null ? 1 : 0) - (lb == null ? 1 : 0);
      }
      final byLen = la.path.length - lb.path.length;
      if (byLen != 0) return byLen;
      final byGen = lb.generation - la.generation;
      return byGen != 0 ? byGen : byBirth(a, b);
    });
    final coming = _query.isEmpty
        ? upcomingDates(tree, now).take(3).toList()
        : <Upcoming>[];

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: tr('Search name', 'Cari nama'),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
        ),
        if (coming.isNotEmpty) ...[
          _header(context, tr('Coming up', 'Akan datang')),
          _group([for (final u in coming) _upcomingTile(context, u, now)]),
        ],
        _header(
          context,
          tr('${people.length} people', '${people.length} orang'),
        ),
        _group([
          for (final p in people)
            ListTile(
              leading: PersonAvatar(p),
              title: Text(p.name),
              subtitle: Text(relationOf(p, links)),
              trailing: Text(p.lifeSpan, style: theme.textTheme.bodySmall),
              onTap: () =>
                  showPerson(context, p, onShowInTree: widget.onShowInTree),
            ),
        ]),
        const SizedBox(height: 72), // room for the Add button
      ],
    );
  }

  /// Rows grouped in one card (sunk into the page in the Slate look).
  Widget _group(List<Widget> rows) => SunkCard(
    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: Column(children: rows),
  );

  Widget _header(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );

  Widget _upcomingTile(BuildContext context, Upcoming u, DateTime now) {
    final days = u.daysFrom(now);
    final when = switch (days) {
      0 => tr('Today!', 'Hari ini!'),
      1 => tr('Tomorrow', 'Esok'),
      _ => tr('In $days days', 'Dalam $days hari'),
    };
    final date = '${u.date.day} ${monthName(u.date.month)}';
    return ListTile(
      leading: CircleAvatar(
        child: Icon(u.isAnniversary ? Icons.favorite : Icons.cake),
      ),
      title: Text(
        u.isAnniversary
            ? '${u.person.name} & ${u.spouse!.name}'
            : u.person.name,
      ),
      subtitle: Text(
        u.isAnniversary
            ? tr(
                '$date · ${u.years} years married',
                '$date · ${u.years} tahun berkahwin',
              )
            : tr('$date · turns ${u.years}', '$date · genap ${u.years} tahun'),
      ),
      trailing: Text(
        when,
        style: TextStyle(
          fontWeight: days <= 1 ? FontWeight.bold : null,
          color: days <= 1 ? Theme.of(context).colorScheme.primary : null,
        ),
      ),
      onTap: () =>
          showPerson(context, u.person, onShowInTree: widget.onShowInTree),
    );
  }
}
