import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../../app/lang.dart';
import '../logic/next_prayer.dart';
import '../models/prayer_day.dart';

/// One planned reminder (pure data, so it can be unit tested).
class PlannedReminder {
  final int id; // unique per day + prayer, e.g. 202611302 = 30 Nov 2026, Asar
  final DateTime at; // when the notification shows
  final String prayer; // "Asar"
  final DateTime prayerTime; // 16:27
  const PlannedReminder(this.id, this.at, this.prayer, this.prayerTime);
}

/// Reminder notifications [leadMinutes] before each of the five prayers.
///
/// Android only keeps scheduled notifications, it does not know prayer times,
/// so we schedule the next [daysAhead] days each time the app opens or the
/// daily background job runs. No azan sound: the normal notification sound.
class PrayerNotifications {
  static const leadMinutes = 5;
  static const daysAhead = 7; // 7 days x 5 prayers = 35 alarms
  static const _enabledKey = 'solat_notify';
  static const _channelId = 'solat_reminder';

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// Sets up the plugin. [onTap] gets the payload ("solat") when the user
  /// taps a reminder while the app is running. Safe to call more than once.
  static Future<void> init({void Function(String? payload)? onTap}) async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    // Prayer times are Malaysia time, so schedule in Malaysia time.
    tz.setLocalLocation(tz.getLocation('Asia/Kuala_Lumpur'));
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_notification'),
      ),
      onDidReceiveNotificationResponse: (r) => onTap?.call(r.payload),
    );
    _ready = true;
  }

  /// Payload of the reminder that opened the app, if any.
  static Future<String?> launchPayload() async {
    final d = await _plugin.getNotificationAppLaunchDetails();
    return (d?.didNotificationLaunchApp ?? false)
        ? d!.notificationResponse?.payload
        : null;
  }

  static Future<bool> isEnabled() async =>
      (await SharedPreferences.getInstance()).getBool(_enabledKey) ?? false;

  static AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// Turns reminders on. Asks Android for permission to notify (Android 13+)
  /// and for exact alarms (so they come on time). Returns false if the user
  /// refused notifications.
  static Future<bool> enable() async {
    await init();
    final allowed = await _android?.requestNotificationsPermission() ?? true;
    if (!allowed) return false;
    if (!(await _android?.canScheduleExactNotifications() ?? true)) {
      // Opens the "Alarms & reminders" setting. If refused, reminders still
      // work but Android may deliver them a few minutes late.
      await _android?.requestExactAlarmsPermission();
    }
    await (await SharedPreferences.getInstance()).setBool(_enabledKey, true);
    return true;
  }

  /// Turns reminders off and removes all scheduled ones.
  static Future<void> disable() async {
    await init();
    await (await SharedPreferences.getInstance()).setBool(_enabledKey, false);
    await _plugin.cancelAllPendingNotifications();
  }

  /// Replaces all scheduled reminders with fresh ones from [days].
  /// Does nothing if reminders are off. Never throws.
  static Future<void> reschedule(List<PrayerDay> days, {String? place}) async {
    try {
      if (!await isEnabled()) return;
      await init();
      await Lang.load(); // the background job starts without the app's language
      await _plugin.cancelAllPendingNotifications();
      final exact = await _android?.canScheduleExactNotifications() ?? false;
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          tr('Prayer reminders', 'Peringatan solat'),
          channelDescription: tr(
            '$leadMinutes minutes before prayer time',
            '$leadMinutes minit sebelum waktu solat',
          ),
          importance: Importance.high,
          priority: Priority.high,
        ),
      );
      for (final r in plan(days, DateTime.now())) {
        await _plugin.zonedSchedule(
          id: r.id,
          scheduledDate: tz.TZDateTime(
            tz.local,
            r.at.year,
            r.at.month,
            r.at.day,
            r.at.hour,
            r.at.minute,
          ),
          notificationDetails: details,
          androidScheduleMode: exact
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
          title: tr(
            '${r.prayer} in $leadMinutes minutes',
            '${r.prayer} dalam $leadMinutes minit',
          ),
          body:
              '${place == null ? '' : '$place · '}${r.prayer} ${hhmm(r.prayerTime)}',
          payload: 'solat',
        );
      }
    } catch (_) {
      // Not supported (e.g. tests) or a platform error: the app still works.
    }
  }

  /// Shows a sample reminder 1 minute from now, scheduled the same way as
  /// real ones, so the user can check sound, permission and timing.
  /// Returns false if notifications are not allowed.
  static Future<bool> sendTest({String? place}) async {
    if (!await enable()) return false; // also turns reminders on
    final exact = await _android?.canScheduleExactNotifications() ?? false;
    final at = tz.TZDateTime.now(tz.local).add(const Duration(minutes: 1));
    await _plugin.zonedSchedule(
      id: 1, // fixed id, never clashes with real ones (those are 9 digits)
      scheduledDate: at,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          tr('Prayer reminders', 'Peringatan solat'),
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      title: tr('Test reminder', 'Ujian peringatan'),
      body: tr(
        '${place == null ? '' : '$place · '}This is how a reminder looks.',
        '${place == null ? '' : '$place · '}Beginilah rupa peringatan.',
      ),
      payload: 'solat',
    );
    return true;
  }

  /// The reminders to schedule: [leadMinutes] before each prayer, from now,
  /// for at most [daysAhead] days.
  static List<PlannedReminder> plan(List<PrayerDay> days, DateTime now) {
    final out = <PlannedReminder>[];
    final until = now.add(const Duration(days: daysAhead));
    for (final d in days) {
      var i = 0;
      for (final e in d.fivePrayers.entries) {
        final at = e.value.subtract(const Duration(minutes: leadMinutes));
        if (at.isAfter(now) && at.isBefore(until)) {
          final id =
              (d.date.year * 10000 + d.date.month * 100 + d.date.day) * 10 + i;
          out.add(PlannedReminder(id, at, e.key, e.value));
        }
        i++;
      }
    }
    return out;
  }
}
