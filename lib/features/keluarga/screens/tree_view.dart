import 'package:material_ui/material_ui.dart';

import '../../../app/look.dart';

import '../../../app/lang.dart';
import '../models/family_tree.dart';
import '../services/keluarga_store.dart';
import 'common.dart';
import 'person_edit_screen.dart';
import 'person_sheet.dart';

/// The interactive family tree, built around one person (you at first):
/// - to the right: parents, grandparents, ... (missing ones are "+" cards)
/// - below: spouse, children and siblings, each row ending with a "+" card.
/// Tap a person for details; double-tap to move the tree onto them.
/// Tap a "+" card to add someone. Drag to move, pinch to zoom.
class TreeView extends StatefulWidget {
  const TreeView({super.key});

  @override
  State<TreeView> createState() => TreeViewState();
}

class TreeViewState extends State<TreeView> {
  String? _focusId;
  final _view = TransformationController();

  static const _maxDepth = 5; // generations shown to the right
  static const _plusDepth = 3; // "+ parent" cards up to great-grandparents
  static const _cardWidth = 170.0;

  /// Moves the tree onto [p] (used by "Show in tree").
  void focusOn(Person p) => _focus(p);

  void _focus(Person p) => setState(() {
    _focusId = p.id;
    _view.value = Matrix4.identity();
  });

  void _add(AddAs a, Person relative) =>
      showPersonForm(context, addAs: a, relative: relative);

  @override
  Widget build(BuildContext context) {
    final store = KeluargaStore.instance;
    final tree = store.tree;
    final focus = tree.person(_focusId) ?? store.me!;
    final theme = Theme.of(context);

    return Column(
      children: [
        if (focus.id != store.meId)
          Material(
            color: theme.colorScheme.surfaceContainerLow,
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.home_outlined),
              title: Text(tr('Back to me', 'Kembali kepada saya')),
              onTap: () => _focus(store.me!),
            ),
          ),
        Expanded(
          child: InteractiveViewer(
            transformationController: _view,
            constrained: false,
            minScale: 0.3,
            maxScale: 2,
            boundaryMargin: const EdgeInsets.all(300),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _section(
                    tr('Parents & grandparents', 'Ibu bapa & datuk nenek'),
                  ),
                  _branch(focus, 1, isFocus: true),
                  const SizedBox(height: 20),
                  _row(
                    tr('Spouse', 'Pasangan'),
                    tree.spousesOf(focus),
                    AddAs.spouse,
                    focus,
                    couple: true,
                  ),
                  _row(
                    tr('Children', 'Anak'),
                    tree.childrenOf(focus),
                    AddAs.child,
                    focus,
                  ),
                  _row(
                    tr('Brothers & sisters', 'Adik-beradik'),
                    tree.siblingsOf(focus),
                    AddAs.sibling,
                    focus,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _section(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );

  /// A row of people (spouses, children, ...) ending with a "+" card.
  Widget _row(
    String title,
    List<Person> people,
    AddAs addAs,
    Person focus, {
    bool couple = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _section(title),
          Row(
            children: [
              for (final p in people)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _card(
                    p,
                    false,
                    detail: couple ? _marriage(focus, p) : null,
                  ),
                ),
              _plus(
                addAs == AddAs.sibling
                    ? tr('Brother / sister', 'Adik-beradik')
                    : addAsLabel(addAs),
                () => _add(addAs, focus),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String? _marriage(Person a, Person b) {
    final rec = KeluargaStore.instance.coupleOf(a.id, b.id);
    final d = rec?.str('married');
    return d == null ? null : '♥ ${d.split('-').first}';
  }

  /// One person and, to the right, their two parent slots.
  Widget _branch(Person p, int depth, {bool isFocus = false}) {
    final tree = KeluargaStore.instance.tree;
    final card = _card(p, isFocus);
    if (depth >= _maxDepth) return card;
    final father = tree.fatherOf(p), mother = tree.motherOf(p);
    final showPlus = depth <= _plusDepth;
    final slots = <Widget>[
      if (father != null)
        _branch(father, depth + 1)
      else if (showPlus)
        _plus(tr('Father', 'Bapa'), () => _add(AddAs.father, p)),
      if (mother != null)
        _branch(mother, depth + 1)
      else if (showPlus)
        _plus(tr('Mother', 'Ibu'), () => _add(AddAs.mother, p)),
    ];
    if (slots.isEmpty) return card;
    return IntrinsicHeight(
      child: Row(
        // Stretch so the lines get the full height; Center keeps the
        // card itself small.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: card),
          SizedBox(
            width: 28,
            child: CustomPaint(
              painter: _Lines(
                slots.length,
                Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final s in slots)
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: s,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _card(Person p, bool isFocus, {String? detail}) {
    final theme = Theme.of(context);
    final c = sexColor(p.sex);
    final sub = [if (p.lifeSpan.isNotEmpty) p.lifeSpan, ?detail].join('  ');
    // Slate: the card is set into the page (sunk, inner shadow), with a
    // thin gender-coloured edge. Wood: a normal card.
    final look = AppLook.of(context);
    const radius = 14.0;
    return SizedBox(
      width: _cardWidth,
      child: Container(
        decoration: BoxDecoration(
          color: look.sunken
              ? look.sunkFill
              : theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: isFocus ? c : c.withValues(alpha: 0.55),
            width: isFocus ? 2 : 1,
          ),
        ),
        foregroundDecoration: null,
        clipBehavior: Clip.antiAlias,
        child: CustomPaint(
          foregroundPainter: look.sunken
              ? const InsetShadowPainter(radius: radius)
              : null,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => showPerson(context, p, onShowInTree: _focus),
              onDoubleTap: () => _focus(p),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    PersonAvatar(p, radius: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge,
                          ),
                          if (sub.isNotEmpty)
                            Text(sub, style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A dashed-looking "+ Father" card that opens the add form.
  Widget _plus(String label, VoidCallback onTap) {
    final theme = Theme.of(context);
    return SizedBox(
      width: _cardWidth,
      height: 54,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          side: BorderSide(color: theme.colorScheme.outlineVariant),
          foregroundColor: theme.colorScheme.onSurfaceVariant,
          alignment: Alignment.centerLeft,
        ),
        icon: const Icon(Icons.add),
        label: Text(label, overflow: TextOverflow.ellipsis),
        onPressed: onTap,
      ),
    );
  }
}

/// Connector: a line from the child card, splitting to each parent slot.
/// Slots have equal height, so their middles are at 1/4 and 3/4 of the
/// height (or 1/2 when there is one).
class _Lines extends CustomPainter {
  final int count;
  final Color color;
  _Lines(this.count, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    final mid = size.height / 2, x = size.width / 2;
    canvas.drawLine(Offset(0, mid), Offset(x, mid), paint);
    final ys = [
      for (var i = 0; i < count; i++) size.height * (2 * i + 1) / (2 * count),
    ];
    canvas.drawLine(Offset(x, ys.first), Offset(x, ys.last), paint);
    for (final y in ys) {
      canvas.drawLine(Offset(x, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_Lines old) => old.count != count || old.color != color;
}
