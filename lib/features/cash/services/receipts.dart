import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';

import '../models/cash_models.dart';
import 'cash_book.dart';

/// Receipt files (photos, PDF, Word...) attached to entries.
///
/// - Phone: kept in the app's private "receipts" folder.
/// - Web: kept in memory for this visit only.
/// - Cloud: uploaded encrypted to R2 at the next sync (see CashSync), and
///   downloaded again when opened on a device that does not have it.
/// File names look like `entryId_time_original.jpg`.
class Receipts {
  static final _webCache = <String, Uint8List>{};

  /// Downloads (and decrypts) a receipt from the cloud. Set by CashCloud.
  static Future<Uint8List> Function(String name)? download;

  static Future<Directory> _dir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/receipts');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Letters, digits and . _ - ( ) and space only (what the cloud accepts).
  static String safeName(String original) {
    final cleaned = original.replaceAll(RegExp(r'[^A-Za-z0-9._ ()-]'), '_');
    final short = cleaned.length > 80
        ? cleaned.substring(cleaned.length - 80)
        : cleaned;
    return short.isEmpty ? 'file' : short;
  }

  /// Adds an extension when [name] has none, guessed from the first bytes
  /// (files shared from other apps often come without one).
  static String withExtension(String name, List<int> bytes) {
    if (name.contains('.')) return name;
    bool starts(List<int> sig) =>
        bytes.length >= sig.length &&
        List.generate(sig.length, (i) => bytes[i] == sig[i]).every((x) => x);
    String? ext;
    if (starts([0x25, 0x50, 0x44, 0x46])) ext = 'pdf';
    if (starts([0xFF, 0xD8, 0xFF])) ext = 'jpg';
    if (starts([0x89, 0x50, 0x4E, 0x47])) ext = 'png';
    if (starts([0x50, 0x4B, 0x03, 0x04])) {
      // Office files are zip files; look for their folder names inside.
      final head = String.fromCharCodes(
        bytes.take(4000).where((b) => b >= 32 && b < 127),
      );
      ext = head.contains('xl/')
          ? 'xlsx'
          : head.contains('word/')
          ? 'docx'
          : head.contains('ppt/')
          ? 'pptx'
          : 'zip';
    }
    return ext == null ? name : '$name.$ext';
  }

  /// Stores a new receipt and queues it for upload. Returns its file name.
  static Future<String> addBytes(
    String entryId,
    String originalName,
    Uint8List bytes,
  ) async {
    final name =
        '${entryId}_${DateTime.now().millisecondsSinceEpoch}_'
        '${safeName(withExtension(originalName, bytes))}';
    await _save(name, bytes);
    final book = await CashBook.open();
    book.markFileUpload(name);
    await book.saveSynced();
    return name;
  }

  static Future<void> _save(String name, Uint8List bytes) async {
    if (kIsWeb) {
      _webCache[name] = bytes;
    } else {
      await File('${(await _dir()).path}/$name').writeAsBytes(bytes);
    }
  }

  /// The receipt if it is on this device, else null.
  static Future<Uint8List?> localBytes(String name) async {
    if (kIsWeb) return _webCache[name];
    final f = File('${(await _dir()).path}/$name');
    return await f.exists() ? f.readAsBytes() : null;
  }

  /// The receipt, downloading it from the cloud if needed (then kept here).
  static Future<Uint8List> load(String name) async {
    final local = await localBytes(name);
    if (local != null) return local;
    final fetch = download;
    if (fetch == null) throw StateError('Receipt not on this device');
    final bytes = await fetch(name);
    await _save(name, bytes);
    return bytes;
  }

  /// Phone only: path of the local copy (downloaded first if needed),
  /// for opening in another app.
  static Future<String> localPath(String name) async {
    await load(name);
    return '${(await _dir()).path}/$name';
  }

  /// Removes a receipt here and queues the cloud delete.
  static Future<void> remove(String name) async {
    if (kIsWeb) {
      _webCache.remove(name);
    } else {
      final f = File('${(await _dir()).path}/$name');
      if (await f.exists()) await f.delete();
    }
    final book = await CashBook.open();
    book.markFileDelete(name);
    await book.saveSynced();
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
        n.endsWith('.gif') ||
        n.endsWith('.heic');
  }

  /// Removes all files of a deleted entry (here and, at sync, in the cloud).
  static Future<void> removeAll(CashEntry e) async {
    for (final f in e.files) {
      await remove(f);
    }
  }
}
