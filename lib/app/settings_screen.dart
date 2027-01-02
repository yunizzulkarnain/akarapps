import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../features/cash/cloud/cash_inbox.dart';
import '../features/cash/screens/cloud_screen.dart';
import '../features/cash/screens/import_screen.dart';
import '../features/cash/services/receipt_reminders.dart';
import 'about_screen.dart';
import 'app_theme.dart';
import 'crash_report.dart';
import 'lang.dart';
import 'look.dart';
import 'language_picker.dart';

/// One place for the technical things: language, sync, import, saved
/// statement passwords, crash reports and test crashes, about.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const _crash = MethodChannel('akarapps/crash');

  void _go(BuildContext context, Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  void _snack(BuildContext context, String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<bool> _confirm(
    BuildContext context,
    String title,
    String body,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(tr('Cancel', 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(tr('Go', 'Teruskan')),
            ),
          ],
        ),
      ) ==
      true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget head(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(
        t,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
    // Slate: each section's rows sit in one sunk card, with thin lines
    // between. Wood: the plain list.
    final sunk = AppLook.of(context).sunken;
    // Each section's icons take one colour from the palette, like the tool
    // tiles on the home screen: purple, coral, orange.
    Widget group(List<Widget> rows, {Color? tint}) {
      if (!sunk) return Column(children: rows);
      final tinted = tint == null
          ? rows
          : [
              for (final r in rows)
                ListTileTheme.merge(iconColor: tint, child: r),
            ];
      rows = tinted;
      return SunkCard(
        margin: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 56, endIndent: 16),
              rows[i],
            ],
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(tr('Settings', 'Tetapan'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          head(tr('General', 'Umum')),
          group(tint: theme.colorScheme.primary, [
            ListTile(
              leading: const Icon(Icons.translate),
              title: Text(tr('Language', 'Bahasa')),
              subtitle: Text(tr('English', 'Bahasa Melayu')),
              onTap: () => pickLanguage(context),
            ),
            ValueListenableBuilder(
              valueListenable: AppTheme.current,
              builder: (context, _, _) => ListTile(
                leading: const Icon(Icons.palette_outlined),
                title: Text(tr('Theme', 'Tema')),
                subtitle: Text(AppTheme.spec.name()),
                onTap: () => pickTheme(context),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(
                tr('About and changelog', 'Tentang dan log perubahan'),
              ),
              onTap: () => _go(context, const AboutScreen()),
            ),
          ]),
          head('AkarCash'),
          group(tint: theme.colorScheme.secondary, [
            ListTile(
              leading: const Icon(Icons.cloud_sync_outlined),
              title: Text(tr('Cloud & Sync', 'Awan & Sync')),
              subtitle: Text(
                tr(
                  'Google sign-in, notes password, sync',
                  'Log masuk Google, kata laluan nota, sync',
                ),
              ),
              onTap: () => _go(context, const CloudScreen()),
            ),
            ValueListenableBuilder(
              valueListenable: ReceiptReminders.words,
              builder: (context, words, _) => ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text(tr('Receipts to keep', 'Resit untuk disimpan')),
                subtitle: Text(
                  words.isEmpty
                      ? tr('Off', 'Tutup')
                      : tr(
                          'Ask for a photo when it says: ${words.join(', ')}',
                          'Minta gambar bila ia sebut: ${words.join(', ')}',
                        ),
                ),
                onTap: () => _editReceiptWords(context, words),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.upload_file),
              title: Text(
                tr('Import from Money Manager', 'Import dari Money Manager'),
              ),
              onTap: () => _go(context, const ImportScreen()),
            ),
            if (!kIsWeb)
              ListTile(
                leading: const Icon(Icons.key_off_outlined),
                title: Text(
                  tr(
                    'Forget statement passwords',
                    'Lupakan kata laluan penyata',
                  ),
                ),
                subtitle: Text(
                  tr(
                    'PDF passwords saved on this phone',
                    'Kata laluan PDF yang disimpan di telefon ini',
                  ),
                ),
                onTap: () async {
                  if (!await _confirm(
                    context,
                    tr('Forget passwords?', 'Lupakan kata laluan?'),
                    tr(
                      'Statements will ask for their password again.',
                      'Penyata akan minta kata laluan semula.',
                    ),
                  )) {
                    return;
                  }
                  await CashInbox.instance.forgetPasswords();
                  if (context.mounted) {
                    _snack(context, tr('Forgotten', 'Sudah dilupakan'));
                  }
                },
              ),
          ]),
          if (!kIsWeb) ...[
            head(tr('Diagnostics', 'Diagnostik')),
            group(tint: theme.colorScheme.tertiary, [
              ListTile(
                leading: const Icon(Icons.outbox_outlined),
                title: Text(
                  tr('Send crash reports now', 'Hantar laporan ranap'),
                ),
                subtitle: Text(
                  tr(
                    'To our own server (needs AkarCash sign-in). Crashlytics sends by itself.',
                    'Ke pelayan sendiri (perlu log masuk AkarCash). Crashlytics hantar sendiri.',
                  ),
                ),
                onTap: () async {
                  await CrashReport.upload();
                  if (context.mounted) _snack(context, tr('Done', 'Selesai'));
                },
              ),
              ListTile(
                leading: const Icon(Icons.bug_report_outlined),
                title: Text(tr('Test: Dart error', 'Ujian: ralat Dart')),
                subtitle: Text(
                  tr(
                    'Logs an error; the app keeps running.',
                    'Rekod satu ralat; aplikasi terus berjalan.',
                  ),
                ),
                onTap: () async {
                  final e = StateError('Test Dart error from Settings');
                  await CrashReport.record(e, StackTrace.current, kind: 'test');
                  await FirebaseCrashlytics.instance.recordError(
                    e,
                    StackTrace.current,
                    reason: 'test from Settings',
                  );
                  if (context.mounted) {
                    _snack(context, tr('Error logged', 'Ralat direkod'));
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.coffee_outlined),
                title: Text(tr('Test: Android crash', 'Ujian: ranap Android')),
                subtitle: Text(
                  tr(
                    'Java/Kotlin exception. The app closes.',
                    'Ralat Java/Kotlin. Aplikasi akan tutup.',
                  ),
                ),
                onTap: () => _testCrash(context, 'testJavaCrash'),
              ),
              ListTile(
                leading: const Icon(Icons.memory),
                title: Text(tr('Test: native crash', 'Ujian: ranap native')),
                subtitle: Text(
                  tr(
                    'C/C++ signal (SIGABRT), like a crash in the Flutter engine. The app closes.',
                    'Isyarat C/C++ (SIGABRT), seperti ranap dalam enjin Flutter. Aplikasi akan tutup.',
                  ),
                ),
                onTap: () => _testCrash(context, 'testNativeCrash'),
              ),
            ]),
          ],
        ],
      ),
    );
  }

  /// Which shops need a receipt photo: words looked for in the note,
  /// description and subcategory. Empty turns it off.
  Future<void> _editReceiptWords(
    BuildContext context,
    List<String> words,
  ) async {
    final c = TextEditingController(text: words.join(', '));
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Receipts to keep', 'Resit untuk disimpan')),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: InputDecoration(
            labelText: tr(
              'Words, separated by commas',
              'Perkataan, pisah dengan koma',
            ),
            helperText: tr(
              'Looked for in the note and subcategory, e.g. lotus. Empty = off.',
              'Dicari dalam nota dan subkategori, cth. lotus. Kosong = tutup.',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: Text(tr('Cancel', 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(tr('Save', 'Simpan')),
          ),
        ],
      ),
    );
    if (ok == true) await ReceiptReminders.setWords(c.text);
  }

  Future<void> _testCrash(BuildContext context, String method) async {
    if (!await _confirm(
      context,
      tr('Crash the app now?', 'Ranapkan aplikasi sekarang?'),
      tr(
        'AkarApps will close. Open it again so the report is sent, then check '
            'Firebase > Crashlytics (a few minutes).',
        'AkarApps akan tutup. Buka semula supaya laporan dihantar, kemudian '
            'semak Firebase > Crashlytics (beberapa minit).',
      ),
    )) {
      return;
    }
    await _crash.invokeMethod(method);
  }
}
