import 'package:material_ui/material_ui.dart';

import '../features/cash/services/cash_book.dart';
import '../features/cash/services/cash_widget_sync.dart';
import '../features/solat/services/background_refresh.dart';
import '../features/keluarga/services/keluarga_widget_sync.dart';
import 'lang.dart';

/// Asks English or Bahasa Melayu, saves it, and refreshes the widgets.
Future<void> pickLanguage(BuildContext context) async {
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

/// Home screen widgets show text saved by the app, so save it again in the
/// new language. Never throws.
Future<void> refreshWidgetsForLanguage() async {
  try {
    await CashWidgetSync.push(await CashBook.open());
  } catch (_) {}
  try {
    await refreshSolat();
  } catch (_) {}
  try {
    await refreshKeluargaWidget();
  } catch (_) {}
}
