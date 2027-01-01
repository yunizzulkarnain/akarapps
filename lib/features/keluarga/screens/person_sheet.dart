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
      return FormRow(
        label: title,
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final x in ps)
              InputChip(
                avatar: PersonAvatar(x, radius: 12),
                label: Text(x.name),
                onPressed: () => setState(() => _id = x.id),
                // Spouses: the pencil edits the marriage date.
                deleteIcon: couple ? const Icon(Icons.edit, size: 16) : null,
                deleteButtonTooltipMessage: tr('Marriage', 'Perkahwinan'),
                onDeleted: couple ? () => editCouple(context, p, x) : null,
              ),
          ],
        ),
      );
    }

    /// A read-only row: label on the left, value on the right.
    Widget info(String label, String? value) {
      if (value == null || value.isEmpty) return const SizedBox.shrink();
      return FormRow(
        label: label,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(value, style: theme.textTheme.bodyLarge),
        ),
      );
    }

    final dead = p.isDeceased(now);
    // Laid out like AkarCash: a centred header, then label/value rows with
    // thin lines between them, then pill buttons.
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Column(
            children: [
              PersonAvatar(p, radius: 36),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  p.name,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
              ),
              Text(
                relationOf(p, links),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
          Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: theme.dividerColor)),
            ),
          ),
          info(tr('Born', 'Lahir'), event(p.birth, p.birthPlace)),
          if (age != null)
            info(
              dead ? tr('Age at death', 'Umur meninggal') : tr('Age', 'Umur'),
              tr('$age years', '$age tahun'),
            ),
          if (dead)
            info(
              tr('Died', 'Meninggal'),
              event(
                p.death,
                p.deathPlace,
              ).ifEmpty(tr('Date not known', 'Tarikh tidak diketahui')),
            ),
          info(tr('Race', 'Bangsa'), p.race),
          info(tr('Ethnic', 'Suku'), p.ethnic),
          info(tr('Religion', 'Agama'), p.religion),
          info(tr('Education', 'Pendidikan'), p.education),
          info(tr('Occupation', 'Pekerjaan'), p.occupation),
          relatives(tr('Parents', 'Ibu bapa'), tree.parentsOf(p)),
          relatives(tr('Spouse', 'Pasangan'), tree.spousesOf(p), couple: true),
          relatives(tr('Siblings', 'Adik-beradik'), tree.siblingsOf(p)),
          relatives(tr('Children', 'Anak'), tree.childrenOf(p)),
          info(tr('Notes', 'Catatan'), p.notes),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(tr('Edit', 'Ubah')),
                  onPressed: () => showPersonForm(context, personId: p.id),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: MenuAnchor(
                        builder: (context, menu, _) => OutlinedButton.icon(
                          icon: const Icon(Icons.person_add_alt),
                          label: Text(tr('Add relative', 'Tambah saudara')),
                          onPressed: () =>
                              menu.isOpen ? menu.close() : menu.open(),
                        ),
                        menuChildren: [
                          for (final a in AddAs.values)
                            if (!(a == AddAs.father &&
                                    tree.fatherOf(p) != null) &&
                                !(a == AddAs.mother &&
                                    tree.motherOf(p) != null))
                              MenuItemButton(
                                onPressed: () => showPersonForm(
                                  context,
                                  addAs: a,
                                  relative: p,
                                ),
                                child: Text(addAsLabel(a)),
                              ),
                        ],
                      ),
                    ),
                    if (widget.onShowInTree != null) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.account_tree_outlined),
                          label: Text(tr('Show in tree', 'Lihat di pokok')),
                          onPressed: () {
                            Navigator.pop(context);
                            widget.onShowInTree!(p);
                          },
                        ),
                      ),
                    ],
                  ],
                ),
                if (p.id != store.meId)
                  TextButton.icon(
                    icon: const Icon(Icons.person_pin_outlined),
                    label: Text(tr('This is me', 'Ini saya')),
                    onPressed: () {
                      store.setMe(p.id);
                      Navigator.pop(context);
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
