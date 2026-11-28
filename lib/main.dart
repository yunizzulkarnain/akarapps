import 'package:material_ui/material_ui.dart';

import 'models/prayer_day.dart';
import 'services/solat_repository.dart';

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

/// Temporary test screen: loads this month for SGR01 (cache first) and shows today.
/// Replaced by the real Today screen in step 5.
class TestScreen extends StatefulWidget {
  const TestScreen({super.key});

  @override
  State<TestScreen> createState() => _TestScreenState();
}

class _TestScreenState extends State<TestScreen> {
  late Future<MonthResult> _month;
  final _repo = SolatRepository();

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// [force] = true downloads again; if offline it falls back to the saved copy.
  void _load({bool force = false}) {
    final now = DateTime.now();
    _month = _repo.getMonth('SGR01', now.year, now.month, forceRefresh: force);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Solat — SGR01 (test)')),
      body: FutureBuilder<MonthResult>(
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
              Text('${j['date']}  •  Hijri ${j['hijri']}'),
              Text('${days.length} days • '
                  '${result.fromCache ? 'from phone storage' : 'downloaded now'} • '
                  'saved ${result.savedAt.toString().substring(0, 16)}'),
              const Divider(),
              for (final k in ['imsak', 'fajr', 'syuruk', 'dhuhr', 'asr', 'maghrib', 'isha'])
                ListTile(title: Text(k), trailing: Text(j[k] as String)),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => setState(() => _load(force: true)),
        child: const Icon(Icons.refresh),
      ),
    );
  }
}
