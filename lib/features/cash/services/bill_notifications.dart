import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/lang.dart';
import '../../solat/services/prayer_notifications.dart';
import '../logic/bill_reminders.dart';
import 'cash_book.dart';

/// Reminders for monthly payments (Bills screen): the day before, on the due
/// day, and 2 days after if not paid. Android only keeps scheduled
/// notifications, so they are planned again when the app opens, when an
/// entry or bill changes, and by the daily background job.
class BillNotifications {
  static const _enabledKey = 'cash_bill_notify';
  static const _channelId = 'cash_bills';
  static final _plugin = FlutterLocalNotificationsPlugin();

  static Future<bool> isEnabled() async =>
      (await SharedPreferences.getInstance()).getBool(_enabledKey) ?? false;

  static AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// Turns reminders on (asks for permission). False if refused.
  static Future<bool> enable() async {
    await PrayerNotifications.init();
    final allowed = await _android?.requestNotificationsPermission() ?? true;
    if (!allowed) return false;
    await (await SharedPreferences.getInstance()).setBool(_enabledKey, true);
    await reschedule();
    return true;
  }

  static Future<void> disable() async {
    await (await SharedPreferences.getInstance()).setBool(_enabledKey, false);
    await _cancelOurs();
  }

  static Future<void> _cancelOurs() async {
    for (final p in await _plugin.pendingNotificationRequests()) {
      if (p.id >= billReminderIdBase) await _plugin.cancel(id: p.id);
    }
  }

  /// Replaces the scheduled bill reminders. Never throws.
  static Future<void> reschedule([CashBook? book]) async {
    try {
      if (!await isEnabled()) return;
      await PrayerNotifications.init();
      await Lang.load();
      book ??= await CashBook.open();
      await _cancelOurs();
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          tr('Monthly payments', 'Bayaran bulanan'),
          channelDescription: tr(
            'Before a monthly payment is due',
            'Sebelum bayaran bulanan perlu dibayar',
          ),
          importance: Importance.high,
          priority: Priority.high,
          largeIcon: const DrawableResourceAndroidBitmap('notification_large'),
        ),
      );
      for (final r in planBillReminders(
        book.bills,
        book.entries,
        DateTime.now(),
      )) {
        final (title, body) = billReminderText(r, tr);
        await _plugin.zonedSchedule(
          id: r.id,
          scheduledDate: tz.TZDateTime(
            tz.local,
            r.at.year,
            r.at.month,
            r.at.day,
            r.at.hour,
          ),
          notificationDetails: details,
          // A few minutes late is fine for a bill.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: title,
          body: body,
          payload: 'cash/bills',
        );
      }
    } catch (_) {
      // Not supported (web, tests) or a platform error: the app still works.
    }
  }

  static Timer? _wait;

  /// At app start: plan now, and again shortly after any entry or bill
  /// changes (paying a bill removes its reminders).
  static void watch(CashBook book) {
    reschedule(book);
    book.changes.addListener(() {
      _wait?.cancel();
      _wait = Timer(const Duration(seconds: 3), () => reschedule(book));
    });
  }

  /// Daily background job.
  static Future<void> refresh() => reschedule();
}
