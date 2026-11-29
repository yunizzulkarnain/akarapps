import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'lang.dart';

/// About: app version and build number, and the changelog.
///
/// The changelog is assets/changelog.txt, one change per line:
/// "2026-11-29|6c86dfa|AkarCash: change the notes password from the phone".
/// The build workflows rewrite it from the git history before each build,
/// so it always matches the installed version.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static Future<(PackageInfo?, List<(String, String, String)>)> _load() async {
    PackageInfo? info;
    try {
      info = await PackageInfo.fromPlatform();
    } catch (_) {}
    final text = await rootBundle.loadString('assets/changelog.txt');
    final changes = <(String, String, String)>[
      for (final line in text.split('\n'))
        if (line.split('|') case [final date, final hash, ...final rest])
          if (!rest.join('|').startsWith('CI:')) // build-system changes
            (date, hash, rest.join('|')),
    ];
    return (info, changes);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('About', 'Tentang'))),
      body: FutureBuilder(
        future: _load(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final (info, changes) = snap.data!;
          final latest = changes.isEmpty ? '' : changes.first.$2;
          // Group by date, newest first (the file is already newest first).
          final byDate = <String, List<String>>{};
          for (final c in changes) {
            byDate.putIfAbsent(c.$1, () => []).add(c.$3);
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'assets/icon/app_icon.png',
                      width: 56,
                      height: 56,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('AkarApps', style: theme.textTheme.titleLarge),
                        Text(
                          info == null
                              ? latest
                              : '${tr('Version', 'Versi')} ${info.version}'
                                    '${info.buildNumber.isEmpty || info.buildNumber == '1' ? '' : ' (${tr('build', 'binaan')} ${info.buildNumber})'}'
                                    '${latest.isEmpty ? '' : ' · $latest'}',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                tr('Changelog', 'Log perubahan'),
                style: theme.textTheme.titleMedium,
              ),
              for (final d in byDate.entries) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 4),
                  child: Text(
                    d.key,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                for (final s in d.value)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('•  '),
                        Expanded(child: Text(s)),
                      ],
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}
