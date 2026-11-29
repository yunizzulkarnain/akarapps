import 'dart:collection';

import '../../../app/lang.dart';
import '../models/family_tree.dart';

/// How one person is linked to "me": the shortest path through the tree,
/// written as steps: U = up to a parent, D = down to a child, S = spouse.
/// Example: "UU" = grandparent, "UD" = sibling, "SU" = parent-in-law.
class Link {
  final String path;
  const Link(this.path);

  /// Generations above me (negative = below me). Spouse steps don't count.
  int get generation =>
      'U'.allMatches(path).length - 'D'.allMatches(path).length;

  /// Related by blood (no marriage on the path).
  bool get blood => !path.contains('S');

  /// A direct ancestor (parent, grandparent, ...).
  bool get ancestor => path.isNotEmpty && !path.contains(RegExp('[DS]'));
}

/// Finds the [Link] from [meId] to everyone reachable in the tree.
Map<String, Link> linksFrom(FamilyTree tree, String meId) {
  final out = <String, Link>{meId: const Link('')};
  final queue = Queue<String>()..add(meId);
  while (queue.isNotEmpty) {
    final id = queue.removeFirst();
    final p = tree.people[id]!;
    final path = out[id]!.path;
    void visit(Person next, String step) {
      if (out.containsKey(next.id)) return;
      out[next.id] = Link(path + step);
      queue.add(next.id);
    }

    // Parents and children before spouses: shorter blood paths win.
    for (final x in tree.parentsOf(p)) {
      visit(x, 'U');
    }
    for (final x in tree.childrenOf(p)) {
      visit(x, 'D');
    }
    for (final x in tree.spousesOf(p)) {
      visit(x, 'S');
    }
  }
  return out;
}

/// "Father", "Grandmother", "Older sister", ... in the current language.
/// [olderThanMe] picks abang/kakak vs adik in Malay (null = unknown).
String relationName(Link link, Sex sex, {bool? olderThanMe}) {
  final m = sex == Sex.male, f = sex == Sex.female;
  String pick(
    String en,
    String ms,
    String enM,
    String msM,
    String enF,
    String msF,
  ) => m ? tr(enM, msM) : (f ? tr(enF, msF) : tr(en, ms));

  final p = link.path;
  if (p.isEmpty) return tr('You', 'Anda');
  if (RegExp(r'^U+$').hasMatch(p)) {
    switch (p.length) {
      case 1:
        return pick('Parent', 'Ibu bapa', 'Father', 'Bapa', 'Mother', 'Ibu');
      case 2:
        return pick(
          'Grandparent',
          'Datuk/Nenek',
          'Grandfather',
          'Datuk',
          'Grandmother',
          'Nenek',
        );
      case 3:
        return pick(
          'Great-grandparent',
          'Moyang',
          'Great-grandfather',
          'Moyang lelaki',
          'Great-grandmother',
          'Moyang perempuan',
        );
      default:
        final greats = 'great-' * (p.length - 2);
        return pick(
          '${_cap(greats)}grandparent',
          'Nenek moyang',
          '${_cap(greats)}grandfather',
          'Nenek moyang (lelaki)',
          '${_cap(greats)}grandmother',
          'Nenek moyang (perempuan)',
        );
    }
  }
  if (RegExp(r'^D+$').hasMatch(p)) {
    switch (p.length) {
      case 1:
        return pick(
          'Child',
          'Anak',
          'Son',
          'Anak lelaki',
          'Daughter',
          'Anak perempuan',
        );
      case 2:
        return pick(
          'Grandchild',
          'Cucu',
          'Grandson',
          'Cucu lelaki',
          'Granddaughter',
          'Cucu perempuan',
        );
      case 3:
        return tr('Great-grandchild', 'Cicit');
      default:
        return tr('Descendant', 'Keturunan');
    }
  }
  switch (p) {
    case 'UD':
      final older = olderThanMe;
      if (m) {
        if (older == true) return tr('Older brother', 'Abang');
        if (older == false) return tr('Younger brother', 'Adik lelaki');
        return tr('Brother', 'Adik-beradik lelaki');
      }
      if (f) {
        if (older == true) return tr('Older sister', 'Kakak');
        if (older == false) return tr('Younger sister', 'Adik perempuan');
        return tr('Sister', 'Adik-beradik perempuan');
      }
      return tr('Sibling', 'Adik-beradik');
    case 'S':
      return pick('Spouse', 'Pasangan', 'Husband', 'Suami', 'Wife', 'Isteri');
    case 'US':
      return pick(
        'Step-parent',
        'Ibu/bapa tiri',
        'Stepfather',
        'Bapa tiri',
        'Stepmother',
        'Ibu tiri',
      );
    case 'SD':
      return tr('Stepchild', 'Anak tiri');
    case 'UUD':
      return pick(
        'Uncle/Aunt',
        'Bapa/Ibu saudara',
        'Uncle',
        'Bapa saudara',
        'Aunt',
        'Ibu saudara',
      );
    case 'UDD':
      return tr(m ? 'Nephew' : (f ? 'Niece' : 'Nephew/Niece'), 'Anak saudara');
    case 'UUDD':
      return tr('Cousin', 'Sepupu');
    case 'SU':
      return pick(
        'Parent-in-law',
        'Mentua',
        'Father-in-law',
        'Bapa mentua',
        'Mother-in-law',
        'Ibu mentua',
      );
    case 'DS':
      return pick(
        'Child-in-law',
        'Menantu',
        'Son-in-law',
        'Menantu',
        'Daughter-in-law',
        'Menantu',
      );
    case 'UDS':
    case 'SUD':
      return pick(
        'Sibling-in-law',
        'Ipar',
        'Brother-in-law',
        'Abang/Adik ipar',
        'Sister-in-law',
        'Kakak/Adik ipar',
      );
  }
  return tr('Relative', 'Saudara');
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// The default "me": the first person in the file. MyHeritage writes the
/// tree owner first.
String? defaultMe(FamilyTree tree) =>
    tree.people.isEmpty ? null : tree.people.keys.first;
