import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../logic/relations.dart';
import '../models/family_tree.dart';
import '../services/keluarga_store.dart';

// Blue and coral, from the Slate (XNTR) palette.
const maleColor = Color(0xFF6FA8EE);
const femaleColor = Color(0xFFEF8F72);

Color sexColor(Sex s) => switch (s) {
  Sex.male => maleColor,
  Sex.female => femaleColor,
  Sex.unknown => Colors.grey,
};

/// Round avatar with the person's initial, tinted by sex.
class PersonAvatar extends StatelessWidget {
  final Person person;
  final double radius;
  const PersonAvatar(this.person, {super.key, this.radius = 20});

  @override
  Widget build(BuildContext context) {
    final c = sexColor(person.sex);
    final initial = person.name.isEmpty ? '?' : person.name[0].toUpperCase();
    final photo = person.photo;
    return CircleAvatar(
      radius: radius,
      backgroundColor: c.withValues(alpha: 0.18),
      foregroundColor: c,
      foregroundImage: photo == null ? null : NetworkImage(photo),
      child: Text(initial, style: TextStyle(fontSize: radius * 0.9)),
    );
  }
}

/// The relation of [p] to "me", e.g. "Datuk" / "Grandfather".
String relationOf(Person p, Map<String, Link> links) {
  final link = links[p.id];
  if (link == null) return tr('Not linked', 'Tiada kaitan');
  final me = KeluargaStore.instance.me;
  bool? older;
  if (me?.birth != null && p.birth != null) {
    older = p.birth!.asDateTime.isBefore(me!.birth!.asDateTime);
  }
  return relationName(link, p.sex, olderThanMe: older);
}

const _monthsMs = [
  'Jan', 'Feb', 'Mac', 'Apr', 'Mei', 'Jun', //
  'Jul', 'Ogo', 'Sep', 'Okt', 'Nov', 'Dis',
];

/// A tree date in the current language: "23 Okt 1982", "1907", "~1850".
String showDate(GDate d) {
  if (!Lang.isMalay) return d.toString();
  final prefix = d.approx ? '~' : '';
  if (d.month == null) return '$prefix${d.year}';
  final mo = _monthsMs[d.month! - 1];
  return d.day == null
      ? '$prefix$mo ${d.year}'
      : '$prefix${d.day} $mo ${d.year}';
}

String monthName(int m) => Lang.isMalay
    ? const [
        'Januari', 'Februari', 'Mac', 'April', 'Mei', 'Jun', //
        'Julai', 'Ogos', 'September', 'Oktober', 'November', 'Disember',
      ][m - 1]
    : const [
        'January', 'February', 'March', 'April', 'May', 'June', //
        'July', 'August', 'September', 'October', 'November', 'December',
      ][m - 1];
