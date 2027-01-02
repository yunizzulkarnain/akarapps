import '../../../app/lang.dart';
import '../../../app/look.dart';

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

    // Build the list: a purple state header, then its zones grouped in one
    // card (sunk into the page in the Slate look).
    final theme = Theme.of(context);
    final rows = <Widget>[];
    final byState = <String, List<Widget>>{};
    for (final z in matches) {
      byState
          .putIfAbsent(z.state, () => [])
          .add(
            ListTile(
              title: Text(z.areas),
              subtitle: Text(z.code),
              trailing: z.code == widget.current
                  ? Icon(Icons.check, color: theme.colorScheme.primary)
                  : null,
              onTap: () => Navigator.pop(context, z.code),
            ),
          );
    }
    for (final e in byState.entries) {
      rows.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            e.key,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ),
      );
      rows.add(
        SunkCard(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          child: Column(children: e.value),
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
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
          ),
          SunkCard(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            child: ListTile(
              leading: Icon(
                Icons.my_location,
                color: theme.colorScheme.tertiary,
              ),
              title: Text(tr('Use current location', 'Guna lokasi semasa')),
              subtitle: Text(
                tr(
                  'Zone and town name from the phone location',
                  'Zon dan nama bandar ikut lokasi telefon',
                ),
              ),
              onTap: () => Navigator.pop(context, ZonePickerScreen.useLocation),
            ),
          ),
          Expanded(
            child: rows.isEmpty
                ? Center(child: Text(tr('No zone found', 'Tiada zon dijumpai')))
                : ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: rows,
                  ),
          ),
        ],
      ),
    );
  }
}
