import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
// latest_all includes alias names such as Asia/Kuala_Lumpur (the smaller
// "latest" set does not, which made every reminder fail).
import 'package:timezone/data/latest_all.dart' as tzdata;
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
  static void Function(String? payload)? _onTap;

  /// Sets up the plugin. [onTap] gets the payload ("solat") when the user
  /// taps a reminder while the app is running. Safe to call more than once.
  static Future<void> init({void Function(String? payload)? onTap}) async {
    // Bill reminders may init first (without onTap): keep the latest one.
    if (onTap != null) _onTap = onTap;
    if (_ready) return;
    setupTimeZone();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_notification'),
      ),
      onDidReceiveNotificationResponse: (r) => _onTap?.call(r.payload),
    );
    _ready = true;
  }

  /// How every reminder looks: AkarApps logo as the big picture on the left,
  /// the small inverted-A badge, wood-brown accent, and it pops up on screen
  /// (high importance). Normal notification sound, no azan.
  static NotificationDetails _details() => NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      tr('Prayer reminders', 'Peringatan solat'),
      channelDescription: tr(
        '$leadMinutes minutes before prayer time',
        '$leadMinutes minit sebelum waktu solat',
      ),
      importance: Importance.high,
      priority: Priority.high,
      largeIcon: const DrawableResourceAndroidBitmap('notification_large'),
      color: const Color(0xFF7A4A24),
    ),
  );

  /// Prayer times are Malaysia time, so reminders are scheduled in Malaysia
  /// time. Public so a test can check it works.
  static void setupTimeZone() {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Kuala_Lumpur'));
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

  /// Removes scheduled prayer reminders only (receipt and bill reminders
  /// use ids from 800000000 up and stay).
  static Future<void> _cancelOurs() async {
    for (final p in await _plugin.pendingNotificationRequests()) {
      if (p.id < 800000000) await _plugin.cancel(id: p.id);
    }
  }

  /// Turns reminders off and removes all scheduled ones.
  static Future<void> disable() async {
    await init();
    await (await SharedPreferences.getInstance()).setBool(_enabledKey, false);
    await _cancelOurs();
  }

  /// Replaces all scheduled reminders with fresh ones from [days].
  /// Does nothing if reminders are off. Never throws.
  static Future<void> reschedule(List<PrayerDay> days, {String? place}) async {
    try {
      if (!await isEnabled()) return;
      await init();
      await Lang.load(); // the background job starts without the app's language
      await _cancelOurs();
      final exact = await _android?.canScheduleExactNotifications() ?? false;
      final details = _details();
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

  /// Test from the Solat menu. Shows a reminder NOW (checks that the phone
  /// can display it) and schedules a second one in 1 minute (checks that
  /// scheduling works). Returns a short status report for the screen.
  /// Turns reminders on if needed.
  static Future<String> sendTest({String? place}) async {
    final allowed = await enable();
    final details = _details();
    final where = place == null ? '' : '$place · ';

    // 1. Right now.
    await _plugin.show(
      id: 1, // fixed ids 1 and 2 never clash with real ones (9 digits)
      title: tr('Test reminder (now)', 'Ujian peringatan (sekarang)'),
      body: tr(
        '${where}This is how a reminder looks.',
        '${where}Beginilah rupa peringatan.',
      ),
      notificationDetails: details,
      payload: 'solat',
    );

    // 2. In 1 minute, scheduled like the real reminders.
    final exact = await _android?.canScheduleExactNotifications() ?? false;
    await _plugin.zonedSchedule(
      id: 2,
      scheduledDate: tz.TZDateTime.now(tz.local)
          .add(const Duration(minutes: 1)),
      notificationDetails: details,
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      title: tr('Test reminder (scheduled)', 'Ujian peringatan (dijadualkan)'),
      body: tr('${where}Scheduling works.', '${where}Penjadualan berfungsi.'),
      payload: 'solat',
    );

    // 3. What Android allows, to help find the problem if nothing shows.
    final enabled = await _android?.areNotificationsEnabled();
    final pending = (await _plugin.pendingNotificationRequests()).length;
    String yn(bool? v) =>
        v == null ? '?' : (v ? tr('yes', 'ya') : tr('NO', 'TIDAK'));
    return [
      tr(
        'Permission asked: ${yn(allowed)}',
        'Kebenaran diminta: ${yn(allowed)}',
      ),
      tr(
        'Notifications allowed: ${yn(enabled)}',
        'Notifikasi dibenarkan: ${yn(enabled)}',
      ),
      tr(
        'Exact alarms allowed: ${yn(exact)}',
        'Penggera tepat dibenarkan: ${yn(exact)}',
      ),
      tr('Reminders scheduled: $pending', 'Peringatan dijadualkan: $pending'),
    ].join('\n');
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
