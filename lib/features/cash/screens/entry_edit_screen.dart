import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';

import '../logic/money.dart';
import '../models/cash_models.dart';
import '../services/cash_book.dart';

/// Add or edit one entry. Opened by the + button, by tapping an entry,
/// or straight from the home screen widget (with [presetCategoryId]).
/// Returns true when something was saved or deleted.
class EntryEditScreen extends StatefulWidget {
  final CashEntry? entry; // null = new entry
  final String? presetCategoryId;
  const EntryEditScreen({super.key, this.entry, this.presetCategoryId});

  @override
  State<EntryEditScreen> createState() => _EntryEditScreenState();
}

class _EntryEditScreenState extends State<EntryEditScreen> {
  CashBook? _book;
  final _amount = TextEditingController();
  final _note = TextEditingController();
  EntryType _type = EntryType.expense;
  DateTime _time = DateTime.now();
  String? _accountId;
  String? _toAccountId;
  String? _categoryId;
  String _sub = '';

  @override
  void initState() {
    super.initState();
    CashBook.open().then((book) {
      final e = widget.entry;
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
        } else {
          final accounts = book.accounts;
          _accountId = book.accountById(book.lastAccountId)?.deleted == false
              ? book.lastAccountId
              : (accounts.isEmpty ? null : accounts.first.id);
          final preset = book.categoryById(widget.presetCategoryId);
          if (preset != null) {
            _categoryId = preset.id;
            _type = preset.isIncome ? EntryType.income : EntryType.expense;
          }
        }
      });
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _save() async {
    final book = _book!;
    final sen = parseRm(_amount.text);
    if (sen == null) {
      return _snack(
        tr('Enter an amount, e.g. 12.50', 'Masukkan jumlah, contoh 12.50'),
      );
    }
    if (_accountId == null) {
      return _snack(tr('Choose an account', 'Pilih akaun'));
    }
    if (_type == EntryType.transfer) {
      if (_toAccountId == null || _toAccountId == _accountId) {
        return _snack(
          tr('Choose a different "To" account', 'Pilih akaun lain untuk "Ke"'),
        );
      }
    } else if (_categoryId == null) {
      return _snack(tr('Choose a category', 'Pilih kategori'));
    }
    final isTransfer = _type == EntryType.transfer;
    await book.putEntry(
      CashEntry(
        id: widget.entry?.id, // same id = replace when editing
        type: _type,
        amountSen: sen,
        accountId: _accountId!,
        toAccountId: isTransfer ? _toAccountId : null,
        categoryId: isTransfer ? null : _categoryId,
        sub: isTransfer ? '' : _sub,
        note: _note.text.trim(),
        time: _time,
      ),
    );
    if (mounted) Navigator.pop(context, true);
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
    await _book!.deleteEntry(widget.entry!);
    if (mounted) Navigator.pop(context, true);
  }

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
          if (editing)
            IconButton(
              tooltip: tr('Delete', 'Padam'),
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: book == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SegmentedButton<EntryType>(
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
                const SizedBox(height: 16),
                // Amount first: it gets the keyboard straight away.
                TextField(
                  controller: _amount,
                  autofocus: !editing,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: Theme.of(context).textTheme.headlineMedium,
                  decoration: InputDecoration(
                    prefixText: 'RM ',
                    labelText: tr('Amount', 'Jumlah'),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                if (_type != EntryType.transfer) ..._categoryPicker(book),
                _accountPicker(
                  book,
                  _type == EntryType.transfer
                      ? tr('From account', 'Dari akaun')
                      : tr('Account', 'Akaun'),
                  _accountId,
                  (id) => setState(() => _accountId = id),
                ),
                if (_type == EntryType.transfer)
                  _accountPicker(
                    book,
                    tr('To account', 'Ke akaun'),
                    _toAccountId,
                    (id) => setState(() => _toAccountId = id),
                  ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event),
                  title: Text(
                    '${_time.day}/${_time.month}/${_time.year} (${dayShort(_time)})  '
                    '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}',
                  ),
                  onTap: _pickDate,
                ),
                TextField(
                  controller: _note,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: tr('Note (optional)', 'Nota (pilihan)'),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.check),
                  label: Text(tr('Save', 'Simpan')),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                ),
              ],
            ),
    );
  }

  /// Category chips, then the chosen category's subcategory chips.
  List<Widget> _categoryPicker(CashBook book) {
    final cats = book.categories(income: _type == EntryType.income);
    final chosen = book.categoryById(_categoryId);
    return [
      Text(
        tr('Category', 'Kategori'),
        style: Theme.of(context).textTheme.labelLarge,
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final c in cats)
            ChoiceChip(
              label: Text('${c.emoji} ${c.name}'),
              selected: c.id == _categoryId,
              onSelected: (_) => setState(() {
                _categoryId = c.id;
                _sub = '';
              }),
            ),
        ],
      ),
      if (chosen != null && chosen.subs.isNotEmpty) ...[
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in chosen.subs)
              FilterChip(
                label: Text(s),
                selected: s == _sub,
                onSelected: (on) => setState(() => _sub = on ? s : ''),
              ),
          ],
        ),
      ],
      const SizedBox(height: 8),
    ];
  }

  Widget _accountPicker(
    CashBook book,
    String label,
    String? value,
    ValueChanged<String?> onChanged,
  ) {
    final accounts = book.accounts;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: DropdownButtonFormField<String>(
        initialValue: accounts.any((a) => a.id == value) ? value : null,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final a in accounts)
            DropdownMenuItem(
              value: a.id,
              child: Text('${a.name}  ·  ${a.group}'),
            ),
        ],
        onChanged: onChanged,
      ),
    );
  }
}
