import 'package:material_ui/material_ui.dart';

import 'lang.dart';
import 'look.dart';
import 'settings_screen.dart';
import 'modules.dart';

/// AkarApps home: a grid with one tile per module.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/icon/app_icon.png',
                width: 32,
                height: 32,
              ),
            ),
            const SizedBox(width: 12),
            const Text('AkarApps'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: tr('Settings', 'Tetapan'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text(
              tr('Your tools', 'Alatan anda'),
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            children: [
              for (final (i, m) in visibleModules.indexed)
                _tile(context, m, _tint(context, i)),
            ],
          ),
        ],
      ),
    );
  }

  /// Each tool gets its own colour from the theme, in turn: purple, coral,
  /// orange, then green (the Slate palette; Wood uses its own colours).
  static Color _tint(BuildContext context, int i) {
    final scheme = Theme.of(context).colorScheme;
    return [
      scheme.primary,
      scheme.secondary,
      scheme.tertiary,
      AppLook.of(context).income,
    ][i % 4];
  }

  /// One tool: a sunk tile with its icon in a tinted circle, then the name
  /// in bold and a short muted line.
  Widget _tile(BuildContext context, AppModule m, Color tint) {
    final theme = Theme.of(context);
    return SunkCard(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            Navigator.push(context, MaterialPageRoute(builder: m.builder)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: tint.withValues(alpha: 0.18),
                foregroundColor: tint,
                child: Icon(m.icon, size: 26),
              ),
              const Spacer(),
              Text(
                m.title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                m.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
