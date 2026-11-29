import 'package:material_ui/material_ui.dart';

import '../features/cash/services/cash_book.dart';
import '../features/cash/services/cash_widget_sync.dart';
import '../features/solat/services/background_refresh.dart';
import 'lang.dart';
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
            tooltip: tr('Language', 'Bahasa'),
            icon: const Icon(Icons.translate),
            onPressed: () => _pickLanguage(context),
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

  Future<void> _pickLanguage(BuildContext context) async {
    final lang = await showDialog<AppLang>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(tr('Language', 'Bahasa')),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, AppLang.en),
            child: const Text('English'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, AppLang.ms),
            child: const Text('Bahasa Melayu'),
          ),
        ],
      ),
    );
    if (lang == null) return;
    await Lang.set(lang);
    await refreshWidgetsForLanguage(); // widget text follows the app language
  }
}

/// Home screen widgets show text saved by the app, so save it again in the
/// new language. Never throws.
Future<void> refreshWidgetsForLanguage() async {
  try {
    await CashWidgetSync.push(await CashBook.open());
  } catch (_) {}
  try {
    await refreshSolat();
  } catch (_) {}
}
