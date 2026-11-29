import 'package:material_ui/material_ui.dart';

import 'about_screen.dart';
import 'lang.dart';
import 'language_picker.dart';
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
            tooltip: tr('About', 'Tentang'),
            icon: const Icon(Icons.info_outline),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AboutScreen()),
            ),
          ),
          IconButton(
            tooltip: tr('Language', 'Bahasa'),
            icon: const Icon(Icons.translate),
            onPressed: () => pickLanguage(context),
          ),
        ],
      ),
      body: GridView.count(
        padding: const EdgeInsets.all(16),
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        children: [
          for (final m in visibleModules)
            Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: m.builder),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(m.icon, size: 36, color: theme.colorScheme.primary),
                      const Spacer(),
                      Text(m.title, style: theme.textTheme.titleMedium),
                      Text(m.subtitle, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
