import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/gedcom_parser.dart';
import '../logic/relations.dart';
import '../models/family_tree.dart';

/// Keeps the imported family tree on this device only (on the web: in this
/// browser). Nothing is sent anywhere. The GEDCOM text is saved as is and
/// read again on start; trees are small, so this is quick.
class KeluargaStore {
  static const _gedKey = 'keluarga_gedcom';
  static const _meKey = 'keluarga_me';

  static final instance = KeluargaStore._();
  KeluargaStore._();

  /// Fires when the tree or "me" changes.
  final changes = ValueNotifier(0);

  FamilyTree tree = FamilyTree({}, {});
  String? meId;
  bool loaded = false;

  Person? get me => tree.person(meId);

  Future<void> load() async {
    if (loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final text = prefs.getString(_gedKey);
    if (text != null) {
      tree = parseGedcom(text);
      meId = prefs.getString(_meKey);
      if (tree.person(meId) == null) meId = defaultMe(tree);
    }
    loaded = true;
    changes.value++;
  }

  /// Reads and saves a GEDCOM file. Throws [FormatException] if it has no
  /// people in it. Returns the number of people.
  Future<int> importGedcom(String text) async {
    final t = parseGedcom(text);
    if (t.isEmpty) {
      throw const FormatException('No people found in this file.');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_gedKey, text);
    tree = t;
    // Keep the same "me" if that person is still in the new file.
    if (t.person(meId) == null) meId = defaultMe(t);
    await prefs.setString(_meKey, meId!);
    changes.value++;
    return t.people.length;
  }

  Future<void> setMe(String id) async {
    meId = id;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_meKey, id);
    changes.value++;
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_gedKey);
    await prefs.remove(_meKey);
    tree = FamilyTree({}, {});
    meId = null;
    changes.value++;
  }
}
