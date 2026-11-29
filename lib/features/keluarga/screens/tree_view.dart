import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../models/family_tree.dart';
import '../services/keluarga_store.dart';
import 'common.dart';
import 'person_sheet.dart';

/// Ancestor tree: the chosen person on the left, parents to the right,
/// grandparents further right, like MyHeritage's "pedigree" view.
/// Above it: their spouse and children, to walk down the tree.
/// Drag to move, pinch (or ctrl + scroll) to zoom.
class TreeView extends StatefulWidget {
  const TreeView({super.key});

  @override
  State<TreeView> createState() => TreeViewState();
}

class TreeViewState extends State<TreeView> {
  String? _focusId;
  final _view = TransformationController();

  static const _maxDepth = 5; // generations shown, including the focus

  /// Centres the tree on [p] (used by "Show in tree").
  void focusOn(Person p) => _focus(p);

  void _focus(Person p) => setState(() {
    _focusId = p.id;
    _view.value = Matrix4.identity();
  });

  @override
  Widget build(BuildContext context) {
    final store = KeluargaStore.instance;
    final tree = store.tree;
    final focus = tree.person(_focusId) ?? store.me!;
    final theme = Theme.of(context);
    final spouses = tree.spousesOf(focus);
    final kids = tree.childrenOf(focus);

    return Column(
      children: [
        Material(
          color: theme.colorScheme.surfaceContainerLow,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(
              children: [
                if (focus.id != store.meId)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      avatar: const Icon(Icons.home_outlined, size: 18),
                      label: Text(tr('Me', 'Saya')),
                      onPressed: () => _focus(store.me!),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    avatar: const Icon(Icons.person_add_alt, size: 18),
                    label: Text(tr('Add relative', 'Tambah saudara')),
                    onPressed: () =>
                        showPerson(context, focus, onShowInTree: _focus),
                  ),
                ),

                for (final s in spouses) _chip(s, Icons.favorite_border),
                for (final k in kids) _chip(k, Icons.child_care),
              ],
            ),
          ),
        ),
        Expanded(
          child: InteractiveViewer(
            transformationController: _view,
            constrained: false,
            minScale: 0.3,
            maxScale: 2,
            boundaryMargin: const EdgeInsets.all(200),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _branch(focus, 1, isFocus: true),
            ),
          ),
        ),
      ],
    );
  }

  Widget _chip(Person p, IconData icon) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ActionChip(
      avatar: Icon(icon, size: 18, color: sexColor(p.sex)),
      label: Text(p.name),
      onPressed: () => _focus(p),
    ),
  );

  /// One person and, to the right, their parents' branches.
  Widget _branch(Person p, int depth, {bool isFocus = false}) {
    final tree = KeluargaStore.instance.tree;
    final parents = depth < _maxDepth
        ? [?tree.fatherOf(p), ?tree.motherOf(p)]
        : const <Person>[];
    final card = _card(p, isFocus);
    if (parents.isEmpty) return card;
    return IntrinsicHeight(
      child: Row(
        // Stretch so the connector gets the full height; Center keeps the
        // card itself small.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: card),
          SizedBox(
            width: 28,
            child: CustomPaint(
              painter: _Lines(
                parents.length,
                Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final x in parents)
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: _branch(x, depth + 1),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _card(Person p, bool isFocus) {
    final theme = Theme.of(context);
    final c = sexColor(p.sex);
    return SizedBox(
      width: 170,
      child: Card(
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: c, width: isFocus ? 2.5 : 1.2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showPerson(context, p, onShowInTree: _focus),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                PersonAvatar(p, radius: 16),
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
                      if (p.lifeSpan.isNotEmpty)
                        Text(p.lifeSpan, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Connector: a line from the child card, splitting to each parent.
/// Parents sit in equal-height slots, so their middles are at 1/4 and 3/4
/// of the height (or 1/2 when only one parent is known).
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
