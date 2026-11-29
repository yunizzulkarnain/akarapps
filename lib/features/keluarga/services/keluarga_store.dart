import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/relations.dart';
import '../models/family_tree.dart';
import '../models/records.dart';

/// The open family tree: its records, kept on this device so it works
/// offline, plus which records still need to go up to the cloud.
///
/// Saved in shared_preferences (on the web: this browser's storage) under
/// `keluarga_tree_<tree id>`. The cloud copy is the real one; this is a
/// cache that is filled again by sync if lost.
class KeluargaStore {
  KeluargaStore._();
  static final instance = KeluargaStore._();

  /// Fires when the tree, "me", or the open tree changes.
  final changes = ValueNotifier(0);

  String? treeId;
  String treeName = '';
  String role = 'editor'; // 'owner' or 'editor'
  final Map<String, Rec> records = {}; // key "kind:id"
  final Set<String> pending = {}; // keys changed here, not yet sent
  int syncSeq = 0; // last cloud change number seen
  String? meId;

  FamilyTree tree = FamilyTree({}, {});

  /// Called after every change made on this device (sync hooks in here).
  VoidCallback? onLocalChange;

  bool get isOwner => role == 'owner';
  Person? get me => tree.person(meId);

  /// Records of the open tree that are not deleted.
  Rec? rec(String kind, String id) {
    final r = records['$kind:$id'];
    return r == null || r.deleted ? null : r;
  }

  Future<void> open(String id, String name, String role) async {
    treeId = id;
    treeName = name;
    this.role = role;
    records.clear();
    pending.clear();
    syncSeq = 0;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('keluarga_tree_$id');
    if (raw != null) {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      syncSeq = j['seq'] as int? ?? 0;
      for (final r in (j['records'] as List).cast<Map<String, dynamic>>()) {
        final rec = Rec(r['kind'] as String, (r['data'] as Map).cast());
        records[rec.key] = rec;
      }
      pending.addAll((j['pending'] as List).cast<String>());
    }
    meId = prefs.getString('keluarga_me_$id');
    _rebuild();
  }

  void close() {
    treeId = null;
    records.clear();
    pending.clear();
    tree = FamilyTree({}, {});
    meId = null;
    changes.value++;
  }

  Future<void> save() async {
    final id = treeId;
    if (id == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'keluarga_tree_$id',
      jsonEncode({
        'seq': syncSeq,
        'records': [
          for (final r in records.values) {'kind': r.kind, 'data': r.data},
        ],
        'pending': pending.toList(),
      }),
    );
  }

  void _rebuild() {
    tree = buildTree(records.values);
    if (tree.person(meId) == null) meId = null;
    meId ??= defaultMe(tree);
    changes.value++;
  }

  /// Saves a new or changed record made on this device.
  Future<void> put(String kind, Map<String, dynamic> data) async {
    final copy = Map<String, dynamic>.of(data)
      ..['updated'] = DateTime.now().millisecondsSinceEpoch;
    copy.removeWhere((k, v) => v == null || v == '');
    final r = Rec(kind, copy);
    records[r.key] = r;
    pending.add(r.key);
    _rebuild();
    await save();
    onLocalChange?.call();
  }

  /// Deletes a record (kept as "deleted" so other devices learn of it).
  Future<void> remove(String kind, String id) =>
      put(kind, {'id': id, 'deleted': true});

  /// Deletes a person, their couples, and the links to them as a parent.
  Future<void> removePerson(String id) async {
    for (final r in records.values.toList()) {
      if (r.deleted) continue;
      if (r.kind == 'couple' && (r.str('a') == id || r.str('b') == id)) {
        await remove('couple', r.id);
      } else if (r.kind == 'person' &&
          (r.str('father') == id || r.str('mother') == id)) {
        final d = Map<String, dynamic>.of(r.data);
        if (d['father'] == id) d.remove('father');
        if (d['mother'] == id) d.remove('mother');
        await put('person', d);
      }
    }
    await remove('person', id);
  }

  /// The couple record of two people, if any.
  Rec? coupleOf(String x, String y) {
    for (final r in records.values) {
      if (r.kind != 'couple' || r.deleted) continue;
      final a = r.str('a'), b = r.str('b');
      if ((a == x && b == y) || (a == y && b == x)) return r;
    }
    return null;
  }

  /// Makes [x] and [y] a couple if they are not one yet.
  Future<void> ensureCouple(String x, String y) async {
    if (x == y || coupleOf(x, y) != null) return;
    // A couple is always a man and a woman.
    final a = tree.person(x)?.sex, b = tree.person(y)?.sex;
    if (a != null && a == b && a != Sex.unknown) return;
    await put('couple', {'id': newId('c'), 'a': x, 'b': y});
  }

  /// Takes records from the cloud. A record changed here and not sent yet
  /// wins over an older cloud copy.
  void applyRemote(List<Rec> incoming) {
    for (final r in incoming) {
      final mine = records[r.key];
      if (mine != null && pending.contains(r.key) && mine.updated > r.updated) {
        continue;
      }
      records[r.key] = r;
      pending.remove(r.key);
    }
    _rebuild();
  }

  Future<void> setMe(String id) async {
    meId = id;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('keluarga_me_$treeId', id);
    changes.value++;
  }
}
