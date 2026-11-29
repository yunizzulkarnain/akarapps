import 'dart:convert';
import 'dart:typed_data';

import '../services/cash_book.dart';
import '../services/receipts.dart';
import 'cloud_api.dart';
import 'note_cipher.dart';

/// Two-way sync between the phone (CashBook) and the cloud (D1 via Worker).
///
/// 1. Pull: ask for every change after the last change number we saw,
///    keep the newer version of each item.
/// 2. Push: send everything changed on this phone since the last push.
/// Notes are encrypted before sending and decrypted after receiving.
class CashSync {
  static const pushChunk = 400;

  /// Free-text fields that are encrypted before upload.
  static const secretFields = [
    'note',
    'desc',
  ]; // Worker accepts up to 500 per call

  final CashBook book;
  final CloudApi api;
  final NoteCipher cipher;

  /// Reads a receipt from this device (null if missing). Replaceable in tests.
  final Future<Uint8List?> Function(String name) readFile;

  CashSync(
    this.book,
    this.api,
    this.cipher, {
    Future<Uint8List?> Function(String name)? readFile,
  }) : readFile = readFile ?? Receipts.localBytes;

  /// Returns (received, sent) counts.
  Future<(int, int)> run() async {
    var received = 0;
    var more = true;
    while (more) {
      final (items, last, hasMore) = await api.pull(book.syncSeq);
      final decoded = <(String, Map<String, dynamic>)>[];
      for (final it in items) {
        final json = jsonDecode(it['data'] as String) as Map<String, dynamic>;
        try {
          for (final f in secretFields) {
            if (json[f] is String) {
              json[f] = await cipher.decrypt(json[f] as String);
            }
          }
        } catch (_) {
          // Encrypted with an older notes password (e.g. this phone's own
          // upload from before a password change). Skip it: the newer copy
          // is on its way up, re-encrypted with the current key.
          continue;
        }
        decoded.add((it['kind'] as String, json));
      }
      book.applyRemote(decoded);
      book.syncSeq = last;
      await book.saveSynced(); // save after each page: safe to stop midway
      received += items.length;
      more = hasMore;
    }

    final todo = book.pendingItems();
    for (var i = 0; i < todo.length; i += pushChunk) {
      final chunk = todo.sublist(
        i,
        i + pushChunk > todo.length ? todo.length : i + pushChunk,
      );
      final items = <Map<String, dynamic>>[];
      for (final (key, json) in chunk) {
        final copy = Map<String, dynamic>.of(json);
        for (final f in secretFields) {
          if (copy[f] is String) {
            copy[f] = await cipher.encrypt(copy[f] as String);
          }
        }
        items.add({
          'kind': key.split(':').first,
          'id': copy['id'],
          'updated': copy['updated'],
          'deleted': copy['deleted'] == true,
          'data': jsonEncode(copy),
        });
      }
      await api.push(items);
      // Clear "pending" only for items not changed again while sending.
      final current = {
        for (final (k, j) in book.pendingItems()) k: j['updated'],
      };
      for (final (key, json) in chunk) {
        if (current[key] == json['updated']) book.pending.remove(key);
      }
      await book.saveSynced();
    }
    await _syncFiles();
    book.lastSyncAt = DateTime.now().millisecondsSinceEpoch;
    await book.saveSynced();
    return (received, todo.length);
  }

  /// Receipts: upload new ones (encrypted), delete removed ones.
  /// One file failing does not stop the others; it is tried next time.
  Future<void> _syncFiles() async {
    for (final name in book.pendingDeletes.toList()) {
      try {
        await api.deleteFile(name);
        book.pendingDeletes.remove(name);
      } catch (_) {}
    }
    for (final name in book.pendingUploads.toList()) {
      try {
        final bytes = await readFile(name);
        if (bytes != null) {
          await api.putFile(name, await cipher.encryptBytes(bytes));
        }
        // Missing here (e.g. added on another device): nothing to send.
        book.pendingUploads.remove(name);
      } catch (_) {}
    }
    await book.saveSynced();
  }
}
