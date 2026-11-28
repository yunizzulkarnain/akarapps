import 'package:material_ui/material_ui.dart';

import 'data/zones.dart';
import 'models/prayer_day.dart';
import 'screens/zone_picker_screen.dart';
import 'services/solat_repository.dart';
import 'services/zone_store.dart';

void main() => runApp(const SolatApp());

class SolatApp extends StatelessWidget {
  const SolatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AkarApps Solat',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const TestScreen(),
    );
  }
}

/// Temporary test screen: loads this month for the chosen zone (cache first)
/// and shows today. Replaced by the real Today screen in step 5.
class TestScreen extends StatefulWidget {
  const TestScreen({super.key});

  @override
  State<TestScreen> createState() => _TestScreenState();
}

class _TestScreenState extends State<TestScreen> {
  final _repo = SolatRepository();
  String? _zone; // null until loaded or chosen
  Future<MonthResult>? _month;

  @override
  void initState() {
    super.initState();
    _start();
  }

  /// Load the saved zone. On first launch there is none, so ask for one.
  Future<void> _start() async {
    final saved = await ZoneStore.load();
    if (!mounted) return;
    if (saved != null) {
      setState(() => _zone = saved);
      _load();
    } else {
      // Wait for the first frame, then open the picker.
      WidgetsBinding.instance.addPostFrameCallback((_) => _pickZone());
    }
  }

  Future<void> _pickZone() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => ZonePickerScreen(current: _zone)),
    );
    if (code == null || code == _zone) return;
    await ZoneStore.save(code);
    setState(() => _zone = code);
    _load();
  }

  /// [force] = true downloads again; if offline it falls back to the saved copy.
  void _load({bool force = false}) {
    final now = DateTime.now();
    setState(() {
      _month = _repo.getMonth(_zone!, now.year, now.month, forceRefresh: force);
    });
  }

  @override
  Widget build(BuildContext context) {
    final zone = _zone == null ? null : zoneByCode(_zone!);
    return Scaffold(
      appBar: AppBar(
        // Tap the title to change zone.
        title: InkWell(
          onTap: _pickZone,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_zone ?? 'Pilih zon'),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
      ),
      body: _month == null
          ? Center(
              child: FilledButton(
                onPressed: _pickZone,
                child: const Text('Pilih zon'),
              ),
            )
          : FutureBuilder<MonthResult>(
              future: _month,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('Error: ${snap.error}'),
                  );
                }
                final result = snap.data!;
                final days = result.days;
                final PrayerDay today = days[DateTime.now().day - 1];
                final j = today.toJson();
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (zone != null) Text('${zone.state}: ${zone.areas}'),
                    Text('${j['date']}  •  Hijri ${j['hijri']}'),
                    Text(
                      '${days.length} days • '
                      '${result.fromCache ? 'from phone storage' : 'downloaded now'} • '
                      'saved ${result.savedAt.toString().substring(0, 16)}',
                    ),
                    const Divider(),
                    for (final k in [
                      'imsak',
                      'fajr',
                      'syuruk',
                      'dhuhr',
                      'asr',
                      'maghrib',
                      'isha',
                    ])
                      ListTile(title: Text(k), trailing: Text(j[k] as String)),
                  ],
                );
              },
            ),
      floatingActionButton: _zone == null
          ? null
          : FloatingActionButton(
              onPressed: () => _load(force: true),
              child: const Icon(Icons.refresh),
            ),
    );
  }
}
