import '../logic/pattern.dart';
import 'pattern_screen.dart';
import 'items_screen.dart';
import '../logic/shop_items.dart';
import '../logic/amount_mask.dart';

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';

import '../../../app/lang.dart';
import '../../../app/look.dart';
import '../logic/money.dart';
import '../logic/cash_summary.dart';
import '../models/cash_models.dart';
import '../services/cash_book.dart';
import '../services/receipts.dart';
import '../services/save_file.dart';

/// Add or edit one entry, as simple rows:
/// type, date, account, category, amount, note, description, receipts.
/// Opened by the + button, by tapping an entry, or from the home screen
/// widget (with [presetCategoryId]). Returns true when something changed.
class EntryEditScreen extends StatefulWidget {
  final CashEntry? entry; // null = new entry
  final String? presetCategoryId;

  /// Paying a monthly bill: category, amount, account and note come from it,
  /// and the entry is linked to the bill (so the bill shows as paid).
  final CashBill? payBill;

  /// Date for a new entry (default now), e.g. a bill's month.
  final DateTime? presetTime;

  const EntryEditScreen({
    super.key,
    this.entry,
    this.presetCategoryId,
    this.payBill,
    this.presetTime,
    this.draft,
  });

  /// A new entry filled in for the user to check (e.g. a bank statement
  /// line from the Inbox). Saved as new; [entry] is for editing.
  final CashEntry? draft;

  @override
  State<EntryEditScreen> createState() => _EntryEditScreenState();
}

class _EntryEditScreenState extends State<EntryEditScreen> {
  CashBook? _book;
  late final String _id = widget.entry?.id ?? newCashId();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _desc = TextEditingController();
  final _amountFocus = FocusNode();
  EntryType _type = EntryType.expense;
  DateTime _time = DateTime.now();
  String? _accountId;
  String? _toAccountId;
  String? _categoryId;
  String _sub = '';
  List<String> _files = [];
  List<ShopItem> _items = []; // products bought (scanned or typed)
  String? _billId; // linked monthly bill, if any

  @override
  void initState() {
    super.initState();
    CashBook.open().then((book) {
      final e = widget.entry ?? widget.draft;
      setState(() {
        _book = book;
        if (e != null) {
          _type = e.type;
          _time = e.time;
          _accountId = e.accountId;
          _toAccountId = e.toAccountId;
          _categoryId = e.categoryId;
          _sub = e.sub;
          _amount.text = formatRm(
            e.amountSen,
            withSymbol: false,
          ).replaceAll(',', '');
          _note.text = e.note;
          _desc.text = e.description;
          _files = [...e.files];
          _items = [...e.items];
          _billId = e.billId;
          if (widget.draft != null && book.accountById(e.accountId) == null) {
            _accountId = book.accounts.isEmpty ? null : book.accounts.first.id;
          }
        } else {
          final last = book.accountById(book.lastAccountId);
          _accountId = last != null && !last.deleted
              ? last.id
              : (book.accounts.isEmpty ? null : book.accounts.first.id);
          final preset = book.categoryById(widget.presetCategoryId);
          if (preset != null) {
            _categoryId = preset.id;
            _type = preset.isIncome ? EntryType.income : EntryType.expense;
          }
          if (widget.presetTime != null) _time = widget.presetTime!;
          final bill = widget.payBill;
          if (bill != null) {
            _type = EntryType.expense;
            _billId = bill.id;
            _categoryId = bill.categoryId;
            _sub = bill.sub;
            _note.text = bill.name;
            if (bill.amountSen > 0) {
              _amount.text = formatRm(
                bill.amountSen,
                withSymbol: false,
              ).replaceAll(',', '');
            }
            final acc = book.accountById(bill.accountId);
            if (acc != null && !acc.deleted) _accountId = acc.id;
          }
        }
      });
      // From the widget the category is known: go straight to the amount.
      if (widget.entry == null &&
          (widget.presetCategoryId != null || widget.payBill != null)) {
        _amountFocus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _desc.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  // ---- Save / delete ----

  Future<void> _save() async {
    final book = _book!;
    final sen = parseRm(_amount.text);
    final isTransfer = _type == EntryType.transfer;
    if (!isTransfer && _categoryId == null) {
      return _snack(tr('Choose a category', 'Pilih kategori'));
    }
    if (sen == null) {
      return _snack(
        tr('Enter an amount, e.g. 12.50', 'Masukkan jumlah, contoh 12.50'),
      );
    }
    if (_accountId == null) {
      return _snack(tr('Choose an account', 'Pilih akaun'));
    }
    if (isTransfer && (_toAccountId == null || _toAccountId == _accountId)) {
      return _snack(
        tr('Choose a different "To" account', 'Pilih akaun lain untuk "Ke"'),
      );
    }
    try {
      await book.putEntry(
        CashEntry(
          id: _id, // same id = replace when editing
          type: _type,
          amountSen: sen,
          accountId: _accountId!,
          toAccountId: isTransfer ? _toAccountId : null,
          categoryId: isTransfer ? null : _categoryId,
          sub: isTransfer ? '' : _sub,
          note: _note.text.trim(),
          description: _desc.text.trim(),
          files: _files,
          items: _type == EntryType.expense ? _items : const [],
          billId: isTransfer ? null : _billId,
          time: _time,
        ),
      );
    } catch (e) {
      return _snack('${tr('Could not save', 'Tidak dapat simpan')}: $e');
    }
    if (!mounted) return;
    // Confirm on the screen we go back to (the list).
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tr('Saved', 'Disimpan')),
        duration: const Duration(seconds: 2),
      ),
    );
    Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Delete this entry?', 'Padam rekod ini?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('Cancel', 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Delete', 'Padam')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await Receipts.removeAll(widget.entry!);
    await _book!.deleteEntry(widget.entry!);
    if (mounted) Navigator.pop(context, true);
  }

  // ---- Pickers ----

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _time,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_time),
    );
    setState(() {
      _time = DateTime(
        d.year,
        d.month,
        d.day,
        t?.hour ?? _time.hour,
        t?.minute ?? _time.minute,
      );
    });
  }

  Future<void> _pickAccount({required bool to}) async {
    final book = _book!;
    final id = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final a in book.accounts)
              ListTile(
                title: Text(a.name),
                subtitle: Text(a.group),
                selected: a.id == (to ? _toAccountId : _accountId),
                onTap: () => Navigator.pop(c, a.id),
              ),
          ],
        ),
      ),
    );
    if (id == null) return;
    setState(() => to ? _toAccountId = id : _accountId = id);
  }

  /// Two columns like Money Manager: categories left, subcategories right.
  Future<void> _pickCategory() async {
    final book = _book!;
    final cats = book.categories(income: _type == EntryType.income);
    final picked = await showModalBottomSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => _CategorySheet(
        book: book,
        income: _type == EntryType.income,
        categories: cats,
        initialCategoryId: _categoryId,
        initialSub: _sub,
      ),
    );
    if (picked == null) return;
    setState(() {
      _categoryId = picked.$1;
      _sub = picked.$2;
    });
    _amountFocus.requestFocus(); // next: the amount
  }

  Future<void> _addReceipt() async {
    final how = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: Text(tr('Take a photo', 'Ambil gambar')),
              onTap: () => Navigator.pop(c, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: Text(tr('Choose a photo', 'Pilih gambar')),
              onTap: () => Navigator.pop(c, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.attach_file),
              title: Text(
                tr('Choose a file (PDF, Word...)', 'Pilih fail (PDF, Word...)'),
              ),
              onTap: () => Navigator.pop(c, 'file'),
            ),
          ],
        ),
      ),
    );
    if (how == null) return;
    String name;
    Uint8List bytes;
    if (how == 'file') {
      final files = await FilePicker.pickFiles(type: FileType.any);
      if (files.isEmpty) return;
      name = files.first.name;
      bytes = await files.first.xFile.readAsBytes();
    } else {
      final img = await ImagePicker().pickImage(
        source: how == 'camera' ? ImageSource.camera : ImageSource.gallery,
        imageQuality: 80, // smaller files, still easy to read
        maxWidth: 2000,
      );
      if (img == null) return;
      name = img.name;
      bytes = await img.readAsBytes();
    }
    if (bytes.length > 20 * 1024 * 1024) {
      return _snack(
        tr('File too big (20 MB max)', 'Fail terlalu besar (maks 20 MB)'),
      );
    }
    final stored = await Receipts.addBytes(_id, name, bytes);
    setState(() => _files.add(stored));
  }

  Future<void> _openReceipt(String name) async {
    try {
      if (!kIsWeb) {
        await OpenFilex.open(await Receipts.localPath(name));
        return;
      }
      final bytes = await Receipts.load(name);
      if (!mounted) return;
      if (Receipts.isImage(name)) {
        await showDialog<void>(
          context: context,
          builder: (c) =>
              Dialog(child: InteractiveViewer(child: Image.memory(bytes))),
        );
      } else {
        // Browser download; older receipts may lack an extension.
        saveBytes(Receipts.withExtension(Receipts.label(name), bytes), bytes);
      }
    } catch (e) {
      _snack(
        tr(
          'Could not open the receipt (sign in and sync first?)',
          'Tidak dapat buka resit (log masuk dan sync dulu?)',
        ),
      );
    }
  }

  Future<void> _removeReceipt(String name) async {
    await Receipts.remove(name);
    setState(() => _files.remove(name));
  }

  // ---- Layout ----

  @override
  Widget build(BuildContext context) {
    final book = _book;
    final editing = widget.entry != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          editing
              ? tr('Edit entry', 'Ubah rekod')
              : tr('New entry', 'Rekod baru'),
        ),
        actions: [
          // Every entry like this one: when, how often, and a chat about it.
          if (editing && _book != null && !widget.entry!.isTransfer)
            IconButton(
              tooltip: tr('See pattern', 'Lihat corak'),
              icon: const Icon(Icons.insights),
              onPressed: () {
                final e = widget.entry!;
                final c = _book!.categoryById(e.categoryId);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PatternScreen(
                      title:
                          '${c?.name ?? ''}${e.sub.isEmpty ? '' : ' › ${e.sub}'}',
                      entries: similarTo(e, _book!.entries),
                    ),
                  ),
                );
              },
            ),
          if (editing)
            IconButton(
              tooltip: tr('Delete', 'Padam'),
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      // Save sits above the phone's navigation bar, always visible.
      bottomNavigationBar: book == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.check),
                  label: Text(tr('Save', 'Simpan')),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                ),
              ),
            ),
      body: book == null
          ? const Center(child: CircularProgressIndicator())
          : _form(book),
    );
  }

  /// Slate: the Expense/Income/Transfer tabs on top, then every field in
  /// one sunk card. Wood: the plain list.
  Widget _form(CashBook book) {
    final rows = _rows(book);
    if (!AppLook.of(context).sunken) {
      return ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: rows,
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        rows.first,
        SunkCard(
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: rows.sublist(1)),
          ),
        ),
      ],
    );
  }

  List<Widget> _rows(CashBook book) {
    final isTransfer = _type == EntryType.transfer;
    final cat = book.categoryById(_categoryId);
    final hint = Theme.of(context).hintColor;
    String accountName(String? id) =>
        book.accountById(id)?.name ?? tr('Choose', 'Pilih');
    String two(int n) => n.toString().padLeft(2, '0');

    return [
      // 1. Expense / Income / Transfer
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: PillTabs<EntryType>(
          segments: [
            ButtonSegment(
              value: EntryType.expense,
              label: Text(tr('Expense', 'Keluar')),
            ),
            ButtonSegment(
              value: EntryType.income,
              label: Text(tr('Income', 'Masuk')),
            ),
            ButtonSegment(
              value: EntryType.transfer,
              label: Text(tr('Transfer', 'Pindah')),
            ),
          ],
          selected: {_type},
          onSelectionChanged: (s) => setState(() {
            if (s.first != _type) {
              _categoryId = null; // categories differ per type
              _sub = '';
            }
            _type = s.first;
          }),
        ),
      ),
      _Row(
        label: tr('Date', 'Tarikh'),
        value:
            '${_time.day}/${_time.month}/${_time.year} (${dayShort(_time)})  '
            '${two(_time.hour)}:${two(_time.minute)}',
        onTap: _pickDate,
      ),
      _Row(
        label: isTransfer ? tr('From', 'Dari') : tr('Account', 'Akaun'),
        value: accountName(_accountId),
        onTap: () => _pickAccount(to: false),
      ),
      if (isTransfer)
        _Row(
          label: tr('To', 'Ke'),
          value: accountName(_toAccountId),
          onTap: () => _pickAccount(to: true),
        ),
      // 2. Category / subcategory
      if (!isTransfer)
        _Row(
          label: tr('Category', 'Kategori'),
          value: cat == null
              ? tr('Choose', 'Pilih')
              : '${cat.emoji} ${cat.name}${_sub.isEmpty ? '' : '  ›  $_sub'}',
          valueColor: cat == null ? hint : null,
          onTap: _pickCategory,
        ),
      // 3. Amount
      _FieldRow(
        label: tr('Amount', 'Jumlah'),
        child: TextField(
          controller: _amount,
          focusNode: _amountFocus,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: Theme.of(context).textTheme.titleLarge,
          decoration: const InputDecoration(
            prefixText: 'RM ',
            border: InputBorder.none,
            hintText: '0.00',
          ),
        ),
      ),
      // 4. Note (short)
      _FieldRow(
        label: tr('Note', 'Nota'),
        child: TextField(
          controller: _note,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            border: InputBorder.none,
            hintText: tr('e.g. Nasi lemak', 'cth. Nasi lemak'),
          ),
        ),
      ),
      // Notes used before: this category's when empty, matches while typing.
      ListenableBuilder(
        listenable: _note,
        builder: (context, _) {
          final book = _book;
          if (book == null) return const SizedBox();
          final notes = noteSuggestions(
            book.entries,
            categoryId: _categoryId,
            sub: _sub,
            typed: _note.text,
          );
          if (notes.isEmpty) return const SizedBox();
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(116, 6, 16, 6),
            child: Row(
              children: [
                for (final n in notes)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(
                      label: Text(n),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _note
                        ..text = n
                        ..selection = TextSelection.collapsed(offset: n.length),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
      // 5. Description (longer)
      _FieldRow(
        label: tr('Description', 'Keterangan'),
        child: TextField(
          controller: _desc,
          minLines: 1,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            border: InputBorder.none,
            hintText: tr('Optional details', 'Butiran (pilihan)'),
          ),
        ),
      ),
      // 6. Items bought: scan barcodes or type them (expenses only)
      if (_type == EntryType.expense)
        _Row(
          label: tr('Items', 'Barang'),
          value: _items.isEmpty
              ? tr('Scan or add items', 'Imbas atau tambah barang')
              : tr(
                  '${_items.length} items · ${showRm(itemsTotal(_items))}',
                  '${_items.length} barang · ${showRm(itemsTotal(_items))}',
                ),
          valueColor: _items.isEmpty ? hint : null,
          icon: Icons.qr_code_scanner,
          onTap: () async {
            final r = await Navigator.push<List<ShopItem>>(
              context,
              MaterialPageRoute(
                builder: (_) => ItemsScreen(
                  items: _items,
                  book: book,
                  entrySen: parseRm(_amount.text),
                ),
              ),
            );
            if (r != null) setState(() => _items = r);
          },
        ),
      // 7. Receipts (encrypted copies go to the cloud at the next sync)
      _Row(
        label: tr('Receipt', 'Resit'),
        value: tr('Add photo or file', 'Tambah gambar atau fail'),
        valueColor: hint,
        icon: Icons.add_a_photo_outlined,
        onTap: _addReceipt,
      ),
      if (_files.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final f in _files) _receiptTile(f)],
          ),
        ),
    ];
  }

  Widget _receiptTile(String name) {
    return InputChip(
      avatar: Icon(
        Receipts.isImage(name) ? Icons.image_outlined : Icons.description,
      ),
      label: Text(Receipts.label(name), overflow: TextOverflow.ellipsis),
      onPressed: () => _openReceipt(name),
      onDeleted: () => _removeReceipt(name),
    );
  }
}

/// Opens an entry by its id (from a notification): loads the book, then
/// shows the entry, or a note if it was deleted.
class EntryByIdScreen extends StatelessWidget {
  final String id;
  const EntryByIdScreen({super.key, required this.id});

  @override
  Widget build(BuildContext context) => FutureBuilder<CashBook>(
    future: CashBook.open(),
    builder: (context, snap) {
      final book = snap.data;
      if (book == null) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final e = book.entries.where((e) => e.id == id).firstOrNull;
      if (e == null) {
        return Scaffold(
          appBar: AppBar(),
          body: Center(child: Text(tr('Entry not found', 'Rekod tiada'))),
        );
      }
      return EntryEditScreen(entry: e);
    },
  );
}

/// Lines between form rows: faint inside Slate's sunk card, normal in Wood.
Color _lineColor(BuildContext context) => AppLook.of(context).sunken
    ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.07)
    : Theme.of(context).dividerColor;

/// One tappable row: label on the left, value on the right.
class _Row extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final IconData? icon;
  final VoidCallback onTap;
  const _Row({
    required this.label,
    required this.value,
    required this.onTap,
    this.valueColor,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: _lineColor(context))),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 100,
              child: Text(label, style: TextStyle(color: theme.hintColor)),
            ),
            Expanded(
              child: Text(
                value,
                style: theme.textTheme.bodyLarge?.copyWith(color: valueColor),
              ),
            ),
            Icon(icon ?? Icons.chevron_right, color: theme.hintColor),
          ],
        ),
      ),
    );
  }
}

/// A row with a text field instead of a value.
class _FieldRow extends StatelessWidget {
  final String label;
  final Widget child;
  const _FieldRow({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: _lineColor(context))),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(label, style: TextStyle(color: theme.hintColor)),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Bottom sheet: categories on the left, the chosen one's subcategories on
/// the right. Returns (category id, subcategory or '').
class _CategorySheet extends StatefulWidget {
  final CashBook book;
  final bool income;
  final List<CashCategory> categories;
  final String? initialCategoryId;
  final String initialSub;
  const _CategorySheet({
    required this.book,
    required this.income,
    required this.categories,
    required this.initialCategoryId,
    required this.initialSub,
  });

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  late String? _open = widget.initialCategoryId;
  late final List<CashCategory> _cats = [...widget.categories];
  bool _sorting = false;

  /// Drag a category to a new place; every category gets its new position.
  Future<void> _moveCategory(int from, int to) async {
    setState(() => _cats.insert(to, _cats.removeAt(from)));
    for (var i = 0; i < _cats.length; i++) {
      if (_cats[i].order != i) {
        _cats[i] = _cats[i].copyWith(order: i);
        await widget.book.putCategory(_cats[i]);
      }
    }
  }

  /// Drag a subcategory of the open category to a new place.
  Future<void> _moveSub(CashCategory c, int from, int to) async {
    final subs = [...c.subs];
    subs.insert(to, subs.removeAt(from));
    final updated = c.copyWith(subs: subs);
    setState(() => _cats[_cats.indexWhere((x) => x.id == c.id)] = updated);
    await widget.book.putCategory(updated);
  }

  Widget _catTile(CashCategory c, int i) => ListTile(
    key: ValueKey(c.id),
    leading: Text(c.emoji, style: const TextStyle(fontSize: 20)),
    title: Text(c.name),
    trailing: _sorting
        ? ReorderableDragStartListener(
            index: i,
            child: const Icon(Icons.drag_handle),
          )
        : c.subs.isEmpty
        ? null
        : const Icon(Icons.chevron_right),
    selected: c.id == _open,
    onTap: () {
      // No subcategories: done. Otherwise show them.
      if (c.subs.isEmpty) {
        if (!_sorting) Navigator.pop(context, (c.id, ''));
      } else {
        setState(() => _open = c.id);
      }
    },
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final open = _cats.where((c) => c.id == _open).firstOrNull;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _sorting
                          ? tr('Drag ≡ to sort', 'Seret ≡ untuk susun')
                          : '',
                      style: TextStyle(color: theme.hintColor),
                    ),
                  ),
                  TextButton.icon(
                    icon: Icon(_sorting ? Icons.check : Icons.sort),
                    label: Text(
                      _sorting ? tr('Done', 'Siap') : tr('Sort', 'Susun'),
                    ),
                    onPressed: () => setState(() => _sorting = !_sorting),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _sorting
                        ? ReorderableListView(
                            buildDefaultDragHandles: false,
                            onReorderItem: _moveCategory,
                            children: [
                              for (var i = 0; i < _cats.length; i++)
                                _catTile(_cats[i], i),
                            ],
                          )
                        : ListView(
                            children: [
                              for (var i = 0; i < _cats.length; i++)
                                _catTile(_cats[i], i),
                            ],
                          ),
                  ),
                  VerticalDivider(width: 1, color: theme.dividerColor),
                  Expanded(
                    child: open == null || open.subs.isEmpty
                        ? const SizedBox()
                        : _sorting
                        ? ReorderableListView(
                            buildDefaultDragHandles: false,
                            onReorderItem: (a, b) => _moveSub(open, a, b),
                            children: [
                              for (var i = 0; i < open.subs.length; i++)
                                ListTile(
                                  key: ValueKey('${open.id}/${open.subs[i]}'),
                                  title: Text(open.subs[i]),
                                  trailing: ReorderableDragStartListener(
                                    index: i,
                                    child: const Icon(Icons.drag_handle),
                                  ),
                                ),
                            ],
                          )
                        : ListView(
                            children: [
                              ListTile(
                                title: Text(
                                  tr('(no subcategory)', '(tiada subkategori)'),
                                  style: TextStyle(color: theme.hintColor),
                                ),
                                onTap: () =>
                                    Navigator.pop(context, (open.id, '')),
                              ),
                              for (final s in open.subs)
                                ListTile(
                                  title: Text(s),
                                  selected:
                                      open.id == widget.initialCategoryId &&
                                      s == widget.initialSub,
                                  onTap: () =>
                                      Navigator.pop(context, (open.id, s)),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
