import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/cash_models.dart';

/// Receipt files (photos, PDF, Word...) attached to entries.
/// Stored in the app's private "receipts" folder as `entryId_time_name`.
class Receipts {
  static Future<Directory> _dir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/receipts');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Copies [source] in and returns the stored file name.
  static Future<String> add(String entryId, File source) async {
    final dir = await _dir();
    final original = source.uri.pathSegments.last;
    final name =
        '${entryId}_${DateTime.now().millisecondsSinceEpoch}_$original';
    await source.copy('${dir.path}/$name');
    return name;
  }

  static Future<File> file(String name) async =>
      File('${(await _dir()).path}/$name');

  static Future<void> remove(String name) async {
    final f = await file(name);
    if (await f.exists()) await f.delete();
  }

  /// Name shown to the user (without the id/time prefix).
  static String label(String name) {
    final parts = name.split('_');
    return parts.length > 2 ? parts.sublist(2).join('_') : name;
  }

  static bool isImage(String name) {
    final n = name.toLowerCase();
    return n.endsWith('.jpg') ||
        n.endsWith('.jpeg') ||
        n.endsWith('.png') ||
        n.endsWith('.webp') ||
        n.endsWith('.heic');
  }

  /// Removes files of a deleted entry.
  static Future<void> removeAll(CashEntry e) async {
    for (final f in e.files) {
      await remove(f);
    }
  }
}
