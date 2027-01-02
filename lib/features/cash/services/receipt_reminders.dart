import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/lang.dart';
import '../../solat/services/prayer_notifications.dart';
import '../logic/money.dart';
import '../logic/receipt_wanted.dart';
import '../models/cash_models.dart';
import 'cash_book.dart';

/// "Snap the receipt": entries that should have a receipt photo (their note
/// mentions e.g. Lotus) are marked in the lists, and a notification asks
/// for the photo once, right after the entry appears (typed here, on the
/// web, or synced). Tapping it opens the entry.
class ReceiptReminders {
  static const _wordsKey = 'cash_receipt_words';
  static const _doneKey = 'cash_receipt_reminded';
  static const _channelId = 'cash_receipts';

  /// Notification ids from here to 900000000 (bill reminders start there).
  static const idBase = 800000000;

  /// The words, e.g. ['lotus'] (matches Runcit › Lotus's or a note saying
  /// Lotus). The lists redraw when it changes.
  static final words = ValueNotifier<List<String>>(const ['lotus']);

  static final _plugin = FlutterLocalNotificationsPlugin();
  static Timer? _wait;

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_wordsKey);
      if (saved != null) words.value = receiptWords(saved);
    } catch (_) {
      // No storage (tests): keep the defaults.
    }
  }

  static Future<void> setWords(String text) async {
    words.value = receiptWords(text);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_wordsKey, words.value.join(', '));
  }

  /// True when the entry should show the "no receipt" mark.
  static bool missing(CashEntry e) => wantsReceipt(e, words.value);

  /// At app start: check now and shortly after every change.
  static void watch(CashBook book) {
    _check(book);
    book.changes.addListener(() {
      _wait?.cancel();
      _wait = Timer(const Duration(seconds: 2), () => _check(book));
    });
  }

  static int _idFor(String entryId) =>
      idBase + (entryId.hashCode & 0x7fffffff) % 99999999;

  static Future<void> _check(CashBook book) async {
    try {
      await PrayerNotifications.init();
      final prefs = await SharedPreferences.getInstance();
      final done = (prefs.getStringList(_doneKey) ?? const []).toSet();
      // A receipt was added: take its notification away.
      for (final e in book.entries) {
        if (done.contains(e.id) && e.files.isNotEmpty) {
          await _plugin.cancel(id: _idFor(e.id));
        }
      }
      final due = receiptsToRemind(
        book.entries,
        words.value,
        done,
        DateTime.now(),
      );
      if (due.isEmpty) return;
      await Lang.load();
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          tr('Receipts to keep', 'Resit untuk disimpan'),
          channelDescription: tr(
            'Asks for a receipt photo for shops you track, like Lotus',
            'Minta gambar resit untuk kedai yang dijejak, seperti Lotus',
          ),
          importance: Importance.high,
          priority: Priority.high,
          largeIcon: const DrawableResourceAndroidBitmap('notification_large'),
        ),
      );
      for (final e in due) {
        final what = e.note.isNotEmpty ? e.note : e.sub;
        await _plugin.show(
          id: _idFor(e.id),
          title: tr('Snap the receipt', 'Ambil gambar resit'),
          body: tr(
            '${formatRm(e.amountSen)} · $what. Tap to add the photo.',
            '${formatRm(e.amountSen)} · $what. Tekan untuk tambah gambar.',
          ),
          notificationDetails: details,
          payload: 'cash/entry?id=${e.id}',
        );
        done.add(e.id);
      }
      // Keep the list short: only entries that still exist.
      final ids = {for (final e in book.entries) e.id};
      await prefs.setStringList(_doneKey, [
        for (final id in done)
          if (ids.contains(id)) id,
      ]);
    } catch (_) {
      // Not supported (web, tests) or a platform error: the app still works.
    }
  }
}
