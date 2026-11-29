import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../../../app/language_picker.dart';
import '../data/sample_gedcom.dart';
import '../models/family_tree.dart';
import '../services/keluarga_store.dart';
import 'members_view.dart';
import 'stats_view.dart';
import 'tree_view.dart';

/// AkarKeluarga: family tree, members (with coming birthdays) and stats,
/// from a GEDCOM file exported from MyHeritage or similar.
class KeluargaHomeScreen extends StatefulWidget {
  const KeluargaHomeScreen({super.key});

  @override
  State<KeluargaHomeScreen> createState() => _KeluargaHomeScreenState();
}

class _KeluargaHomeScreenState extends State<KeluargaHomeScreen> {
  final _store = KeluargaStore.instance;
  int _tab = 0;
  final _treeKey = GlobalKey<TreeViewState>();

  @override
  void initState() {
    super.initState();
    _store.load();
  }

  void _showInTree(Person p) {
    setState(() => _tab = 0);
    // Let the tree tab build, then focus it on [p].
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _treeKey.currentState?.focusOn(p);
    });
  }

  Future<void> _import() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final files = await FilePicker.pickFiles(type: FileType.any);
      if (files.isEmpty) return;
      final bytes = await files.first.xFile.readAsBytes();
      final n = await _store.importGedcom(
        utf8.decode(bytes, allowMalformed: true),
      );
      messenger.showSnackBar(
        SnackBar(content: Text(tr('$n people imported', '$n orang diimport'))),
      );
    } on FormatException {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'This is not a GEDCOM (.ged) family tree file.',
              'Ini bukan fail salasilah GEDCOM (.ged).',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Remove family tree?', 'Padam salasilah?')),
        content: Text(
          tr(
            'This removes the tree from this device only. You can import it again.',
            'Ini memadam salasilah dari peranti ini sahaja. Anda boleh import semula.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('Cancel', 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Remove', 'Padam')),
          ),
        ],
      ),
    );
    if (ok == true) await _store.clear();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: _store.changes,
      builder: (context, _, _) {
        final hasTree = _store.loaded && !_store.tree.isEmpty;
        return Scaffold(
          appBar: AppBar(
            title: const Text('AkarKeluarga'),
            actions: [
              if (hasTree)
                IconButton(
                  tooltip: tr('Import GEDCOM', 'Import GEDCOM'),
                  icon: const Icon(Icons.upload_file),
                  onPressed: _import,
                ),
              PopupMenuButton<String>(
                onSelected: (v) =>
                    v == 'clear' ? _clear() : pickLanguage(context),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'lang',
                    child: Text(tr('Language', 'Bahasa')),
                  ),
                  if (hasTree)
                    PopupMenuItem(
                      value: 'clear',
                      child: Text(tr('Remove tree', 'Padam salasilah')),
                    ),
                ],
              ),
            ],
          ),
          body: !_store.loaded
              ? const Center(child: CircularProgressIndicator())
              : !hasTree
              ? _empty(context)
              : IndexedStack(
                  index: _tab,
                  children: [
                    TreeView(key: _treeKey),
                    MembersView(onShowInTree: _showInTree),
                    StatsView(onShowInTree: _showInTree),
                  ],
                ),
          bottomNavigationBar: hasTree
              ? NavigationBar(
                  selectedIndex: _tab,
                  onDestinationSelected: (i) => setState(() => _tab = i),
                  destinations: [
                    NavigationDestination(
                      icon: const Icon(Icons.account_tree_outlined),
                      label: tr('Tree', 'Pokok'),
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.people_outline),
                      label: tr('Family', 'Ahli'),
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.bar_chart),
                      label: tr('Stats', 'Statistik'),
                    ),
                  ],
                )
              : null,
        );
      },
    );
  }

  Widget _empty(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(Icons.diversity_3, size: 64, color: theme.colorScheme.primary),
        const SizedBox(height: 16),
        Text(
          tr('Bring in your family tree', 'Bawa masuk salasilah keluarga anda'),
          style: theme.textTheme.headlineSmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        Text(
          tr(
            'Export your tree as a GEDCOM (.ged) file from MyHeritage:\n'
                '1. Family tree → Manage trees\n'
                '2. Your tree → Actions → Export to GEDCOM\n'
                '3. Download the file from the email they send\n'
                '4. Import it here',
            'Eksport salasilah sebagai fail GEDCOM (.ged) dari MyHeritage:\n'
                '1. Family tree → Manage trees\n'
                '2. Salasilah anda → Actions → Export to GEDCOM\n'
                '3. Muat turun fail dari e-mel mereka\n'
                '4. Import di sini',
          ),
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          icon: const Icon(Icons.upload_file),
          label: Text(tr('Import GEDCOM file', 'Import fail GEDCOM')),
          onPressed: _import,
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.science_outlined),
          label: Text(tr('Try a sample family', 'Cuba keluarga contoh')),
          onPressed: () => _store.importGedcom(sampleGedcom),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Icon(Icons.lock_outline, size: 18, color: theme.hintColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tr(
                  'Your tree stays on this device (in this browser on the web). It is not uploaded anywhere.',
                  'Salasilah anda kekal dalam peranti ini (dalam pelayar ini di web). Ia tidak dimuat naik ke mana-mana.',
                ),
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
