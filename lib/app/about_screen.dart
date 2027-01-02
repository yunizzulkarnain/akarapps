import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'lang.dart';
import 'look.dart';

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
          final version = info == null
              ? latest
              : '${tr('Version', 'Versi')} ${info.version}'
                    '${info.buildNumber.isEmpty || info.buildNumber == '1' ? '' : ' (${tr('build', 'binaan')} ${info.buildNumber})'}'
                    '${latest.isEmpty ? '' : ' · $latest'}';
          // Slate look, like the rest of the app: a centred header, then
          // each day's changes grouped in a sunk card under a purple date.
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 24),
            children: [
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Image.asset(
                    'assets/icon/app_icon.png',
                    width: 88,
                    height: 88,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'AkarApps',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              if (version.isNotEmpty)
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      version,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  tr('Changelog', 'Log perubahan'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              for (final d in byDate.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
                  child: Text(
                    d.key,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                SunkCard(
                  margin: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final (i, line) in d.value.indexed) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            indent: 16,
                            endIndent: 16,
                            color: theme.dividerColor,
                          ),
                        _change(context, line),
                      ],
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

  /// One change: the module (text before ":") as a small coloured tag, then
  /// the rest. "AkarCash: stats screen" -> [AkarCash] stats screen.
  Widget _change(BuildContext context, String line) {
    final theme = Theme.of(context);
    final colon = line.indexOf(':');
    final tag = colon > 0 && colon < 24 ? line.substring(0, colon) : null;
    final text = tag == null ? line : line.substring(colon + 1).trim();
    final color = _tagColor(context, tag);
    return Container(
      width: double.infinity, // full width, so the text starts on the left
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (tag != null)
            Container(
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                tag,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          Text(text),
        ],
      ),
    );
  }

  /// Tag colours follow the home screen tiles: Solat purple, AkarCash
  /// coral, AkarKeluarga orange; anything else green.
  static Color _tagColor(BuildContext context, String? tag) {
    final scheme = Theme.of(context).colorScheme;
    final t = (tag ?? '').toLowerCase();
    if (t.contains('solat')) return scheme.primary;
    if (t.contains('cash')) return scheme.secondary;
    if (t.contains('keluarga')) return scheme.tertiary;
    return AppLook.of(context).income;
  }
}
