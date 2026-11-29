import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../logic/relations.dart';
import '../models/family_tree.dart';
import '../services/keluarga_store.dart';
import 'common.dart';
import 'person_edit_screen.dart';

/// Opens a sheet with one person's details. Tapping a relative inside it
/// shows that relative instead. [onShowInTree] centres the tree on them.
Future<void> showPerson(
  BuildContext context,
  Person person, {
  void Function(Person)? onShowInTree,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PersonSheet(person, onShowInTree),
  );
}

class _PersonSheet extends StatefulWidget {
  final Person start;
  final void Function(Person)? onShowInTree;
  const _PersonSheet(this.start, this.onShowInTree);

  @override
  State<_PersonSheet> createState() => _PersonSheetState();
}

class _PersonSheetState extends State<_PersonSheet> {
  late String _id = widget.start.id;

  @override
  Widget build(BuildContext context) {
    final store = KeluargaStore.instance;
    // Rebuild when the tree changes (an edit here, or a sync).
    return ValueListenableBuilder(
      valueListenable: store.changes,
      builder: (context, _, _) {
        final p = store.tree.person(_id);
        if (p == null) return const SizedBox(height: 120);
        return _sheet(context, p);
      },
    );
  }

  Widget _sheet(BuildContext context, Person p) {
    final store = KeluargaStore.instance;
    final tree = store.tree;
    final now = DateTime.now();
    final links = linksFrom(tree, store.meId!);
    final theme = Theme.of(context);
    final age = p.age(now);

    String event(GDate? d, String? place) =>
        [if (d != null) showDate(d), ?place].join(' · ');

    Widget relatives(String title, List<Person> ps, {bool couple = false}) {
      if (ps.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final x in ps)
                  InputChip(
                    avatar: PersonAvatar(x, radius: 12),
                    label: Text(x.name),
                    onPressed: () => setState(() => _id = x.id),
                    // Spouses: the pencil edits the marriage date.
                    deleteIcon: couple
                        ? const Icon(Icons.edit, size: 16)
                        : null,
                    deleteButtonTooltipMessage: tr('Marriage', 'Perkahwinan'),
                    onDeleted: couple ? () => editCouple(context, p, x) : null,
                  ),
              ],
            ),
          ],
        ),
      );
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Row(
            children: [
              PersonAvatar(p, radius: 28),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, style: theme.textTheme.titleLarge),
                    Text(
                      relationOf(p, links),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (p.birth != null || p.birthPlace != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.cake_outlined),
              title: Text(tr('Born', 'Lahir')),
              subtitle: Text(event(p.birth, p.birthPlace)),
            ),
          if (p.isDeceased(now))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.local_florist_outlined),
              title: Text(tr('Died', 'Meninggal dunia')),
              subtitle: Text(
                event(
                  p.death,
                  p.deathPlace,
                ).ifEmpty(tr('Date not known', 'Tarikh tidak diketahui')),
              ),
            ),
          if (age != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.hourglass_bottom),
              title: Text(
                p.isDeceased(now)
                    ? tr('Age at death', 'Umur ketika meninggal')
                    : tr('Age', 'Umur'),
              ),
              subtitle: Text(tr('$age years', '$age tahun')),
            ),
          if (p.education != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.school_outlined),
              title: Text(tr('Education', 'Pendidikan')),
              subtitle: Text(p.education!),
            ),
          if (p.occupation != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.work_outline),
              title: Text(tr('Occupation', 'Pekerjaan')),
              subtitle: Text(p.occupation!),
            ),
          if (p.religion != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.mosque_outlined),
              title: Text(tr('Religion', 'Agama')),
              subtitle: Text(p.religion!),
            ),
          if (p.race != null || p.ethnic != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.diversity_1_outlined),
              title: Text(tr('Race · ethnic group', 'Bangsa · suku')),
              subtitle: Text([?p.race, ?p.ethnic].join(' · ')),
            ),
          if (p.notes.isNotEmpty)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.notes),
              title: Text(tr('Notes', 'Catatan')),
              subtitle: Text(p.notes),
            ),
          relatives(tr('Parents', 'Ibu bapa'), tree.parentsOf(p)),
          relatives(tr('Spouse', 'Pasangan'), tree.spousesOf(p), couple: true),
          relatives(tr('Siblings', 'Adik-beradik'), tree.siblingsOf(p)),
          relatives(tr('Children', 'Anak'), tree.childrenOf(p)),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.edit_outlined),
                label: Text(tr('Edit', 'Ubah')),
                onPressed: () => showPersonForm(context, personId: p.id),
              ),
              MenuAnchor(
                builder: (context, menu, _) => FilledButton.tonalIcon(
                  icon: const Icon(Icons.person_add_alt),
                  label: Text(tr('Add relative', 'Tambah saudara')),
                  onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                ),
                menuChildren: [
                  for (final a in AddAs.values)
                    if (!(a == AddAs.father && tree.fatherOf(p) != null) &&
                        !(a == AddAs.mother && tree.motherOf(p) != null))
                      MenuItemButton(
                        onPressed: () =>
                            showPersonForm(context, addAs: a, relative: p),
                        child: Text(addAsLabel(a)),
                      ),
                ],
              ),
              if (widget.onShowInTree != null)
                OutlinedButton.icon(
                  icon: const Icon(Icons.account_tree_outlined),
                  label: Text(tr('Show in tree', 'Lihat dalam pokok')),
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onShowInTree!(p);
                  },
                ),
              if (p.id != store.meId)
                OutlinedButton.icon(
                  icon: const Icon(Icons.person_pin_outlined),
                  label: Text(tr('This is me', 'Ini saya')),
                  onPressed: () {
                    store.setMe(p.id);
                    Navigator.pop(context);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
