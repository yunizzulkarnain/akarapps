import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';

import '../logic/money.dart';
import '../models/cash_models.dart';
import '../services/cash_book.dart';
import '../services/money_manager_import.dart';

/// Runs in a background isolate. Top-level on purpose: a closure inside the
/// State class could try to copy the whole screen to the other isolate.
MoneyManagerImport _parseFile(
  Uint8List bytes,
  List<CashAccount> accounts,
  List<CashCategory> categories,
) => MoneyManagerImport.parse(
  MoneyManagerImport.rowsFromXlsx(bytes),
  existingAccounts: accounts,
  existingCategories: categories,
);

/// Import history from the Money Manager app's Excel export.
/// Safe to run again with a newer export: the same rows are not doubled.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  String _status = '';
  bool _busy = false;
  MoneyManagerImport? _result;

  Future<void> _pick() async {
    // Any file type: files shared from WhatsApp or other apps often don't
    // say they are Excel, and a strict filter hides or greys them out.
    // We check the content ourselves below.
    final files = await FilePicker.pickFiles(type: FileType.any);
    if (files.isEmpty) return;
    setState(() {
      _busy = true;
      _result = null;
      _status = tr('Reading file...', 'Membaca fail...');
    });
    try {
      final bytes = await files.first.xFile.readAsBytes();
      // Every .xlsx file is a zip file, which starts with "PK".
      if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4B) {
        throw FormatException(
          tr(
            'This is not an Excel (.xlsx) file.',
            'Ini bukan fail Excel (.xlsx).',
          ),
        );
      }
      final book = await CashBook.open();
      final accounts = book.accounts;
      final categories = [
        ...book.categories(income: false),
        ...book.categories(income: true),
      ];
      // Reading 10,000+ rows takes a few seconds: do it off the UI thread
      // so the screen does not freeze.
      final result = await Isolate.run(
        () => _parseFile(bytes, accounts, categories),
      );
      final first = result.entries.isEmpty
          ? null
          : result.entries
                .map((e) => e.time)
                .reduce((a, b) => a.isBefore(b) ? a : b);
      setState(() {
        _result = result;
        _status =
            '${result.entries.length} ${tr('entries', 'rekod')}'
            '${first == null ? '' : ' ${tr('since', 'sejak')} ${monthLabel(first)}'}, '
            '${result.accounts.length} ${tr('accounts', 'akaun')}, '
            '${result.categories.length} ${tr('categories', 'kategori')}.'
            '${result.skipped > 0 ? '\n${result.skipped} ${tr('rows could not be read.', 'baris tidak dapat dibaca.')}' : ''}';
      });
    } catch (e) {
      setState(
        () => _status =
            '${tr('Could not read the file', 'Fail tidak dapat dibaca')}: $e',
      );
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final r = _result!;
    setState(() {
      _busy = true;
      _status = tr('Saving...', 'Menyimpan...');
    });
    final book = await CashBook.open();
    await book.importAll(
      accounts: r.accounts,
      categories: r.categories,
      entries: r.entries,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = null;
      _status = tr(
        'Done! ${r.entries.length} entries imported.',
        'Siap! ${r.entries.length} rekod diimport.',
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          tr('Import from Money Manager', 'Import dari Money Manager'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            tr(
              'In Money Manager: More > Backup > Export Excel. '
                  'Then choose that .xlsx file here.\n\n'
                  'You can import again with a newer file: the same entries '
                  'will not be doubled.',
              'Dalam Money Manager: More > Backup > Export Excel. '
                  'Kemudian pilih fail .xlsx itu di sini.\n\n'
                  'Boleh import lagi dengan fail baru: rekod yang sama tidak '
                  'akan berganda.',
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.upload_file),
            label: Text(tr('Choose Excel file', 'Pilih fail Excel')),
          ),
          const SizedBox(height: 16),
          if (_busy) const LinearProgressIndicator(),
          Text(_status),
          if (_result != null && !_busy) ...[
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _import,
              child: Text(tr('Import now', 'Import sekarang')),
            ),
          ],
        ],
      ),
    );
  }
}
