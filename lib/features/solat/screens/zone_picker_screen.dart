import '../../../app/lang.dart';

import 'package:material_ui/material_ui.dart';

import '../data/zones.dart';

/// Full-screen list of zones, grouped by state, with a search box.
/// Returns the chosen zone code with Navigator.pop, [useLocation] if the user
/// wants the zone from the phone's location, or null if cancelled.
class ZonePickerScreen extends StatefulWidget {
  const ZonePickerScreen({super.key, this.current});

  /// Returned when the user taps "Guna lokasi semasa".
  static const useLocation = '__location__';

  final String? current; // ticked in the list

  @override
  State<ZonePickerScreen> createState() => _ZonePickerScreenState();
}

class _ZonePickerScreenState extends State<ZonePickerScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    // Match on code, state or area name, e.g. "shah alam", "sgr", "johor".
    final matches = zones
        .where(
          (z) =>
              z.code.toLowerCase().contains(q) ||
              z.state.toLowerCase().contains(q) ||
              z.areas.toLowerCase().contains(q),
        )
        .toList();

    // Build the list: a state header, then its zones.
    final rows = <Widget>[];
    String? lastState;
    for (final z in matches) {
      if (z.state != lastState) {
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(z.state, style: Theme.of(context).textTheme.titleSmall),
          ),
        );
        lastState = z.state;
      }
      rows.add(
        ListTile(
          title: Text(z.areas),
          subtitle: Text(z.code),
          trailing: z.code == widget.current ? const Icon(Icons.check) : null,
          onTap: () => Navigator.pop(context, z.code),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(tr('Choose zone', 'Pilih zon'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: tr(
                  'Search area, state or code',
                  'Cari kawasan, negeri atau kod',
                ),
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.my_location),
            title: Text(tr('Use current location', 'Guna lokasi semasa')),
            subtitle: Text(
              tr(
                'Zone and town name from the phone location',
                'Zon dan nama bandar ikut lokasi telefon',
              ),
            ),
            onTap: () => Navigator.pop(context, ZonePickerScreen.useLocation),
          ),
          const Divider(height: 1),
          Expanded(
            child: rows.isEmpty
                ? Center(child: Text(tr('No zone found', 'Tiada zon dijumpai')))
                : ListView(children: rows),
          ),
        ],
      ),
    );
  }
}
