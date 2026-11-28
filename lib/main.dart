import 'package:material_ui/material_ui.dart';

import 'models/prayer_day.dart';
import 'services/solat_service.dart';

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

/// Temporary screen for Day 1 step 2: fetches this month for SGR01 and shows today.
/// Replaced by the real Today screen in step 5.
class TestScreen extends StatefulWidget {
  const TestScreen({super.key});

  @override
  State<TestScreen> createState() => _TestScreenState();
}

class _TestScreenState extends State<TestScreen> {
  late Future<List<PrayerDay>> _month;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final now = DateTime.now();
    _month = SolatService().fetchMonth('SGR01', now.year, now.month);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Solat — SGR01 (test)')),
      body: FutureBuilder<List<PrayerDay>>(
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
          final days = snap.data!;
          final today = days[DateTime.now().day - 1];
          final j = today.toJson();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('${j['date']}  •  Hijri ${j['hijri']}'),
              Text('Fetched ${days.length} days'),
              const Divider(),
              for (final k in ['imsak', 'fajr', 'syuruk', 'dhuhr', 'asr', 'maghrib', 'isha'])
                ListTile(title: Text(k), trailing: Text(j[k] as String)),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => setState(_load),
        child: const Icon(Icons.refresh),
      ),
    );
  }
}
