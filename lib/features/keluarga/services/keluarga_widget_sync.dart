import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/lang.dart';
import '../logic/upcoming.dart';
import '../models/family_tree.dart';
import 'keluarga_store.dart';

/// Sends the coming birthdays and anniversaries to the home screen widget
/// (android/.../KeluargaWidgetProvider.kt), saved under "keluarga_json".
///
/// The widget gets the next events with their dates, and works out "in N
/// days" itself each time it redraws, so the countdown stays right even if
/// the app is not opened for a while. The daily background job refreshes
/// the list too ([refreshKeluargaWidget]).
class KeluargaWidgetSync {
  static const provider = 'com.akarapps.hub.KeluargaWidgetProvider';

  /// Never throws: a widget problem must not break the app.
  static Future<void> push(FamilyTree tree) async {
    if (kIsWeb) return; // widgets are Android-only
    try {
      await HomeWidget.saveWidgetData<String>(
        'keluarga_json',
        buildJson(tree, DateTime.now()),
      );
      await HomeWidget.updateWidget(qualifiedAndroidName: provider);
    } catch (_) {
      // No widget support (e.g. in tests): ignore.
    }
  }

  static String buildJson(FamilyTree tree, DateTime now) {
    String two(int n) => n.toString().padLeft(2, '0');
    final events = upcomingDates(tree, now).take(12);
    return jsonEncode({
      // Texts in the app language; %d / %s are filled in by the widget.
      'title': tr('Next birthday', 'Hari jadi seterusnya'),
      'today': tr('Today!', 'Hari ini!'),
      'tomorrow': tr('Tomorrow', 'Esok'),
      'inDays': tr('In %d days', 'Dalam %d hari'),
      'daysWord': tr('days', 'hari'),
      'turns': tr('turns %d', 'genap %d tahun'),
      'married': tr('%d years married', '%d tahun berkahwin'),
      'then': tr('Then', 'Kemudian'),
      'empty': tr(
        'Add birth dates in AkarKeluarga',
        'Tambah tarikh lahir dalam AkarKeluarga',
      ),
      'events': [
        for (final e in events)
          {
            'date': '${e.date.year}-${two(e.date.month)}-${two(e.date.day)}',
            'name': e.isAnniversary
                ? '${_first(e.person.name)} & ${_first(e.spouse!.name)}'
                : e.person.name,
            'years': e.years,
            'kind': e.isAnniversary ? 'anniversary' : 'birthday',
          },
      ],
    });
  }

  /// First word of a name, to keep "Ali & Siti" short on the widget.
  static String _first(String name) => name.split(' ').first;
}

/// Daily background job: redraw the widget from the tree saved on the
/// phone (no network needed), so the list moves on after each birthday.
Future<void> refreshKeluargaWidget() async {
  final prefs = await SharedPreferences.getInstance();
  final treeId = prefs.getString('keluarga_open_tree');
  if (treeId == null) return;
  final store = KeluargaStore.instance;
  if (store.treeId != treeId) await store.open(treeId, '', 'editor');
  await KeluargaWidgetSync.push(store.tree);
}
