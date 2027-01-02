import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../../../app/look.dart';
import '../data/zones.dart';
import '../logic/next_prayer.dart';
import '../models/prayer_day.dart';
import '../services/solat_loader.dart';
import '../services/location_zone.dart';
import '../services/prayer_notifications.dart';
import '../services/solat_repository.dart';
import '../services/widget_sync.dart';
import '../services/zone_store.dart';
import 'zone_picker_screen.dart';

/// Main screen: today's times for the chosen zone, next prayer highlighted.
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  final _repo = SolatRepository();
  String? _zone;
  String? _place; // town name when the zone comes from location, e.g. "Kajang"
  bool _notify = false; // reminders 5 min before each prayer
  List<PrayerDay> _days = []; // this month (+ next month near month end)
  MonthResult? _info; // where this month's data came from
  String? _error;
  bool _loading = false;
  DateTime _now = DateTime.now();
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // Update the countdown and highlight every 20 s. Also handles midnight.
    _tick = Timer.periodic(const Duration(seconds: 20), (_) => _onTick());
    _start();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _onTick() {
    final now = DateTime.now();
    final newMonth = now.month != _now.month;
    setState(() => _now = now);
    if (newMonth && _zone != null) _load(); // crossed into a new month
  }

  Future<void> _start() async {
    final saved = await ZoneStore.load();
    _place = await ZoneStore.loadPlace();
    _notify = await PrayerNotifications.isEnabled();
    if (!mounted) return;
    if (saved != null) {
      _zone = saved;
      await _load();
      // In location mode, quietly check if we moved (never shows a prompt).
      if (await ZoneStore.isAuto()) _useLocation(ask: false);
    } else {
      // First launch: try the phone's location first. Only if that fails
      // (location off, permission denied, no signal) open the zone list.
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!await _useLocation(ask: true) && mounted) _pickZone();
      });
    }
  }

  Future<void> _pickZone() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => ZonePickerScreen(current: _zone)),
    );
    if (code == null) return;
    if (code == ZonePickerScreen.useLocation) {
      await _useLocation(ask: true);
      return;
    }
    await ZoneStore.save(code);
    setState(() => _place = null);
    _zone = code;
    await _load();
  }

  /// Sets zone + town from the phone's location. [ask] = user tapped it,
  /// so permission prompts and error messages are fine.
  /// Returns true if the zone was set from location.
  Future<bool> _useLocation({required bool ask}) async {
    if (ask && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('Finding your location...', 'Mencari lokasi...')),
        ),
      );
    }
    try {
      final found = await locateZone(ask: ask);
      await ZoneStore.saveAuto(found.zone, found.place);
      if (!mounted) return true;
      final zoneChanged = found.zone != _zone;
      setState(() {
        _place = found.place;
        _zone = found.zone;
      });
      // Reload if the zone changed; otherwise just refresh the widget's name.
      if (zoneChanged) {
        await _load();
      } else {
        await WidgetSync.push(found.zone, _days, place: found.place);
        await PrayerNotifications.reschedule(_days, place: found.place);
      }
      return true;
    } catch (e) {
      if (ask && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
      return false;
    }
  }

  /// Loads this month (+ next month near month end). [force] re-downloads.
  Future<void> _load({bool force = false}) async {
    final zone = _zone!;
    final now = DateTime.now();
    setState(() {
      _loading = true;
      _error = null;
      _now = now;
    });
    try {
      final loaded = await loadDays(_repo, zone, now, force: force);
      if (!mounted || zone != _zone) return; // zone changed while loading
      setState(() {
        _days = loaded.days;
        _info = loaded.thisMonth;
      });
      await WidgetSync.push(
        zone,
        loaded.days,
      ); // keep the home screen widget in step
    } catch (e) {
      if (mounted) {
        setState(
          () => _error =
              '${tr('Could not download prayer times.', 'Tidak dapat muat turun waktu solat.')}\n$e',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Menu > Test reminder: one notification now, one in 1 minute, and a
  /// short report of what Android allows.
  Future<void> _sendTestReminder() async {
    String report;
    try {
      report = await PrayerNotifications.sendTest(place: _place);
      if (mounted && !_notify && await PrayerNotifications.isEnabled()) {
        setState(() => _notify = true);
        await PrayerNotifications.reschedule(_days, place: _place);
        report += '\n${tr('(Reminders turned on)', '(Peringatan dihidupkan)')}';
      }
    } catch (e) {
      report = 'Error: $e'; // show the real error, never fail silently
    }
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Test reminder', 'Ujian peringatan')),
        content: Text(report),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  /// Bell button: turn reminders on (asks permission) or off.
  Future<void> _toggleNotify() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_notify) {
      await PrayerNotifications.disable();
      setState(() => _notify = false);
      messenger.showSnackBar(
        SnackBar(content: Text(tr('Reminders off', 'Peringatan dimatikan'))),
      );
      return;
    }
    bool ok;
    try {
      ok = await PrayerNotifications.enable();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
      return;
    }
    if (!mounted) return;
    setState(() => _notify = ok);
    if (ok) {
      await PrayerNotifications.reschedule(_days, place: _place);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Reminder ${PrayerNotifications.leadMinutes} minutes before each prayer',
              'Peringatan ${PrayerNotifications.leadMinutes} minit sebelum waktu solat',
            ),
          ),
        ),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Notifications not allowed. Allow them in the phone Settings.',
              'Kebenaran notifikasi tidak diberi. Benarkan di Tetapan telefon.',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: InkWell(
          onTap: _pickZone,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  _zone == null
                      ? tr('Choose zone', 'Pilih zon')
                      : (_place ?? _zone!),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
        actions: [
          if (_zone != null)
            IconButton(
              tooltip: _notify
                  ? tr('Turn reminders off', 'Matikan peringatan')
                  : tr('Turn reminders on', 'Hidupkan peringatan'),
              onPressed: _toggleNotify,
              icon: Icon(
                _notify
                    ? Icons.notifications_active
                    : Icons.notifications_off_outlined,
              ),
            ),
          if (_zone != null)
            IconButton(
              tooltip: tr('Refresh', 'Muat semula'),
              onPressed: _loading ? null : () => _load(force: true),
              icon: const Icon(Icons.refresh),
            ),
          if (_zone != null)
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'test') _sendTestReminder();
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'test',
                  child: Text(tr('Test reminder', 'Uji peringatan')),
                ),
              ],
            ),
        ],
      ),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    if (_zone == null) {
      return Center(
        child: FilledButton(
          onPressed: _pickZone,
          child: Text(tr('Choose zone', 'Pilih zon')),
        ),
      );
    }
    final today = findToday(_days, _now);
    if (today == null) {
      if (_loading) return const Center(child: CircularProgressIndicator());
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error ??
                    tr('No data for today.', 'Tiada data untuk hari ini.'),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => _load(force: true),
                child: Text(tr('Try again', 'Cuba lagi')),
              ),
            ],
          ),
        ),
      );
    }

    final next = findNextPrayer(_days, _now);
    final zone = zoneByCode(_zone!);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final look = AppLook.of(context);

    return RefreshIndicator(
      onRefresh: () => _load(force: true),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ---- Header: date, hijri, area ----
          Text(
            longDate(_now),
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            hijriText(today.hijri),
            style: theme.textTheme.titleMedium?.copyWith(
              color: look.sunken ? scheme.primary : null,
            ),
          ),
          if (zone != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${zone.code} • ${zone.areas}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 16),

          // ---- Next prayer card ----
          // Slate: a sunk card with a ring showing how much of the time
          // since the last prayer has passed. Wood: the original card.
          if (next != null && look.rings)
            _nextRingCard(context, today, next)
          else if (next != null)
            Card(
              color: scheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Text(
                      tr('Next prayer', 'Waktu seterusnya'),
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${next.name}  ${hhmm(next.time)}',
                      style: theme.textTheme.headlineMedium,
                    ),
                    Text(
                      tr('in %s', 'dalam %s').replaceFirst(
                        '%s',
                        countdownText(next.time.difference(_now)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),

          // ---- Today's list (grouped in one sunk card on Slate) ----
          SunkCard(
            margin: look.sunken
                ? const EdgeInsets.symmetric(vertical: 4)
                : EdgeInsets.zero,
            child: Padding(
              padding: EdgeInsets.all(look.sunken ? 6 : 0),
              child: Column(
                children: [
                  _row(context, 'Imsak', today.imsak, minor: true),
                  for (final e in today.fivePrayers.entries) ...[
                    _row(
                      context,
                      e.key,
                      e.value,
                      highlight: next != null && next.time == e.value,
                    ),
                    if (e.value == today.fajr)
                      _row(
                        context,
                        tr('Sunrise', 'Syuruk'),
                        today.syuruk,
                        minor: true,
                      ),
                  ],
                ],
              ),
            ),
          ),

          // ---- Data source note ----
          if (_info != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                '${_info!.fromCache ? tr('Saved', 'Disimpan') : tr('Downloaded', 'Dimuat turun')} '
                '${_info!.savedAt.toString().substring(0, 16)} • ${tr('Source', 'Sumber')}: JAKIM',
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: scheme.error),
              textAlign: TextAlign.center,
            ),
        ],
      ),
    );
  }

  /// Next prayer in a sunk card: name and countdown on the left, a ring on
  /// the right filling up from the last prayer (or midnight) to the next.
  Widget _nextRingCard(BuildContext context, PrayerDay today, NextPrayer next) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final times = [
      today.fajr,
      today.syuruk,
      ...today.fivePrayers.values.skip(1),
    ]..sort();
    final before = times.where((t) => !t.isAfter(_now)).toList();
    final from = before.isEmpty ? today.date : before.last;
    final span = next.time.difference(from).inSeconds;
    final done = span <= 0
        ? 0.0
        : (_now.difference(from).inSeconds / span).clamp(0.0, 1.0);
    return SunkCard(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Next prayer', 'Waktu seterusnya'),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    next.name,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    tr('in %s', 'dalam %s').replaceFirst(
                      '%s',
                      countdownText(next.time.difference(_now)),
                    ),
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            ProgressRing(value: done, center: hhmm(next.time), size: 96),
          ],
        ),
      ),
    );
  }

  /// One prayer row. [minor] = Imsak/Syuruk (not prayers, shown smaller).
  Widget _row(
    BuildContext context,
    String name,
    DateTime time, {
    bool highlight = false,
    bool minor = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final look = AppLook.of(context);
    // Slate: the next prayer is a purple pill with white text (like the
    // widget). Wood: a soft highlight.
    final pill = highlight && look.sunken;
    final style = minor
        ? TextStyle(color: scheme.onSurfaceVariant)
        : TextStyle(
            fontSize: 18,
            fontWeight: highlight ? FontWeight.bold : FontWeight.normal,
            color: pill ? look.pillText : null,
          );
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: pill
            ? look.pillFill
            : highlight
            ? scheme.secondaryContainer
            : null,
        borderRadius: BorderRadius.circular(pill ? 16 : 12),
      ),
      child: ListTile(
        dense: minor,
        title: Text(name, style: style),
        trailing: Text(hhmm(time), style: style),
      ),
    );
  }
}
