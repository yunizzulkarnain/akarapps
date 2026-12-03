import 'dart:convert';
import 'dart:io';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../features/cash/cloud/cash_cloud.dart';

/// Our own small crash reporter (next to Firebase Crashlytics).
///
/// - Flutter errors are recorded here ([record]).
/// - Android crashes are saved by android/.../AkarApp.kt and fetched here.
/// - Everything waits in files/crash_queue.json until [upload] sends it to
///   the AkarCash Worker (POST /crash, needs the AkarCash Google sign-in).
///   Claude/the developer reads them from the D1 table "crashes".
class CrashReport {
  static const _channel = MethodChannel('akarapps/crash');
  static const _maxQueue = 30;

  /// Recent steps ("widget link akarapps://cash/add"), sent with each report.
  static final List<String> _trail = [];

  static void log(String msg) {
    if (kIsWeb) return;
    _trail.add('${DateTime.now().toIso8601String().substring(11, 23)} $msg');
    if (_trail.length > 30) _trail.removeAt(0);
    try {
      FirebaseCrashlytics.instance.log(msg);
    } catch (_) {}
  }

  static Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/crash_queue.json');

  static Future<List<Map<String, dynamic>>> _read() async {
    try {
      final f = await _file();
      if (!await f.exists()) return [];
      return (jsonDecode(await f.readAsString()) as List)
          .cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _write(List<Map<String, dynamic>> q) async {
    final keep = q.length > _maxQueue ? q.sublist(q.length - _maxQueue) : q;
    await (await _file()).writeAsString(jsonEncode(keep));
  }

  /// Saves a Flutter error for the next upload.
  static Future<void> record(
    Object error,
    StackTrace? stack, {
    String kind = 'flutter',
  }) async {
    if (kIsWeb) return;
    try {
      final text = '$error\n\n$stack\n\n--- steps ---\n${_trail.join('\n')}';
      final q = await _read();
      // The same error again and again: keep one.
      if (q.any((r) => r['text'] == text)) return;
      q.add({
        'time': DateTime.now().millisecondsSinceEpoch,
        'kind': kind,
        'text': text,
      });
      await _write(q);
    } catch (_) {}
  }

  static bool _uploading = false;

  /// Fetches Android's saved crashes and sends everything waiting.
  static Future<void> upload() async {
    if (kIsWeb || _uploading) return;
    _uploading = true;
    try {
      final q = await _read();
      try {
        final native = await _channel.invokeListMethod<Map>('collect') ?? [];
        q.addAll(native.map((m) => m.cast<String, dynamic>()));
        await _write(q);
      } catch (_) {}
      if (q.isEmpty) return;

      final cloud = CashCloud.instance;
      await cloud.load();
      if (!cloud.loggedIn) return; // kept until signed in

      final info = await PackageInfo.fromPlatform();
      final device = await _channel.invokeMethod<String>('device') ?? '';
      final version = '${info.version}+${info.buildNumber}';
      await cloud.api.sendCrashes([
        for (final r in q)
          {...r, 'version': r['version'] ?? version, 'device': device},
      ]);
      await _write([]);
    } catch (_) {
      // No internet etc.: try again next start.
    } finally {
      _uploading = false;
    }
  }
}
