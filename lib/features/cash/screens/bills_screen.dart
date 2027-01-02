import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../../../app/look.dart';
import '../logic/amount_mask.dart';
import '../logic/bills.dart';
import '../logic/money.dart';
import '../models/cash_models.dart';
import '../services/bill_notifications.dart';
import '../services/cash_book.dart';
import 'cash_home_screen.dart' show expenseColor;
import 'entry_edit_screen.dart';
import 'stats_screen.dart' show BarsPainter, statsSection;

/// Bills checklist for one month: paid, due or overdue. Tap an unpaid bill
/// to pay it (a new entry filled in from the bill). Manage the bill list,
/// or find repeating payments in the history.
class BillsScreen extends StatefulWidget {
  final DateTime month;
  const BillsScreen({super.key, required this.month});

  @override
  State<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends State<BillsScreen> {
  CashBook? _book;
  late DateTime _month = widget.month;

  @override
  void initState() {
    super.initState();
    CashBook.open().then((b) => setState(() => _book = b));
    if (!kIsWeb) {
      BillNotifications.isEnabled().then((v) => setState(() => _notify = v));
    }
  }

  bool _notify = false;

  Future<void> _toggleNotify() async {
    final on = !_notify;
    var ok = true;
    if (on) {
      ok = await BillNotifications.enable();
    } else {
      await BillNotifications.disable();
    }
    if (!mounted) return;
    setState(() => _notify = on && ok);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          !ok
              ? tr(
                  'Notifications are not allowed for AkarApps',
                  'Notifikasi tidak dibenarkan untuk AkarApps',
                )
              : on
              ? tr(
                  'Reminders on: 9am the day before, on the day, and 2 days '
                      'after if not paid',
                  'Peringatan hidup: 9 pagi sehari sebelum, pada hari itu, '
                      'dan 2 hari selepas jika belum dibayar',
                )
              : tr('Reminders off', 'Peringatan dimatikan'),
        ),
      ),
    );
  }

  Future<void> _go(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Monthly payments', 'Bayaran bulanan')),
        actions: [
          if (!kIsWeb)
            IconButton(
              tooltip: tr('Reminders', 'Peringatan'),
              icon: Icon(
                _notify
                    ? Icons.notifications_active
                    : Icons.notifications_off_outlined,
              ),
              onPressed: _toggleNotify,
            ),
          IconButton(
            tooltip: tr('Find them in my history', 'Cari dalam sejarah'),
            icon: const Icon(Icons.auto_awesome),
            onPressed: book == null ? null : () => _suggest(book),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: tr('New monthly payment', 'Bayaran bulanan baru'),
        onPressed: book == null ? null : () => _edit(book, null),
        child: const Icon(Icons.add),
      ),
      body: book == null
          ? const Center(child: CircularProgressIndicator())
          : ListenableBuilder(
              listenable: Listenable.merge([book.changes, AmountMask.hidden]),
              builder: (context, _) => _body(book),
            ),
    );
  }

  /// Total paid for monthly payments in the last 6 months; the shown month
  /// is the last bar. Tap a month to open it.
  Widget _history(CashBook book) {
    final theme = Theme.of(context);
    final history = billsHistory(book.bills, book.entries, _month);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        children: [
          SizedBox(
            height: 100,
            child: CustomPaint(
              size: Size.infinite,
              painter: BarsPainter([
                for (final h in history) (0, h.$2),
              ], gridColor: theme.dividerColor),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              for (final h in history)
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _month = h.$1),
                    child: Column(
                      children: [
                        Text(
                          monthLabel(h.$1).split(' ').first,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: h.$1 == _month ? FontWeight.bold : null,
                          ),
                        ),
                        Text(
                          AmountMask.hidden.value
                              ? '•••'
                              : (h.$2 / 100).toStringAsFixed(0),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _body(CashBook book) {
    final theme = Theme.of(context);
    final list = billsForMonth(
      book.bills,
      book.entries,
      _month,
      DateTime.now(),
    );
    final paid = list.where((s) => s.state == BillState.paid).length;
    return ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: () => setState(
                () => _month = DateTime(_month.year, _month.month - 1),
              ),
            ),
            Text(monthLabel(_month), style: theme.textTheme.titleLarge),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: () => setState(
                () => _month = DateTime(_month.year, _month.month + 1),
              ),
            ),
          ],
        ),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              children: [
                Text(
                  tr(
                    'No monthly payments yet: bills, loans, groceries, any '
                        'category. Add them with +, or let the app find '
                        'payments that repeat every month.',
                    'Belum ada bayaran bulanan: bil, pinjaman, barang dapur, '
                        'apa-apa kategori. Tambah dengan +, atau biar app cari '
                        'bayaran yang berulang setiap bulan.',
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => _suggest(book),
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(
                    tr('Find them in my history', 'Cari dalam sejarah'),
                  ),
                ),
              ],
            ),
          )
        else ...[
          statsSection(
            context,
            padding: const EdgeInsets.only(top: 14, bottom: 6),
            [
              _history(book),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: AppLook.of(context).rings
                    ? Row(
                        children: [
                          ProgressRing(
                            value: paid / list.length,
                            center: '$paid',
                            caption: tr(
                              'of ${list.length}',
                              'dari ${list.length}',
                            ),
                          ),
                          const SizedBox(width: 16),
                          Text(
                            tr(
                              '$paid of ${list.length} paid',
                              '$paid daripada ${list.length} dibayar',
                            ),
                            style: theme.textTheme.titleMedium,
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr(
                              '$paid of ${list.length} paid',
                              '$paid daripada ${list.length} dibayar',
                            ),
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(value: paid / list.length),
                        ],
                      ),
              ),
            ],
          ),
          // Slate: the bills sit in one sunk card with thin lines between.
          statsSection(context, [
            for (var i = 0; i < list.length; i++) ...[
              if (i > 0 && AppLook.of(context).sunken)
                const Divider(height: 1, indent: 16, endIndent: 16),
              _tile(book, list[i]),
            ],
          ]),
        ],
      ],
    );
  }

  Widget _tile(CashBook book, BillStatus s) {
    final b = s.bill;
    final cat = book.categoryById(b.categoryId);
    final theme = Theme.of(context);
    final dueText =
        '${s.dueDate.day} ${monthLabel(s.dueDate).split(' ').first}';
    final (IconData icon, Color color, String status) = switch (s.state) {
      BillState.paid => (
        Icons.check_circle,
        Colors.green,
        '${tr('Paid', 'Dibayar')} ${showRm(s.paidSen)} · '
            '${s.payments.last.time.day}/${s.payments.last.time.month}',
      ),
      BillState.overdue => (
        Icons.error,
        expenseColor,
        '${tr('Not paid, was due', 'Belum dibayar, tarikh akhir')} $dueText',
      ),
      BillState.due => (
        Icons.schedule,
        theme.colorScheme.primary,
        '${tr('Due', 'Tarikh akhir')} $dueText',
      ),
      BillState.upcoming => (
        Icons.event,
        theme.hintColor,
        '${tr('Due', 'Tarikh akhir')} $dueText',
      ),
    };
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text('${cat?.emoji ?? ''} ${b.name}'),
      subtitle: Text(status, style: TextStyle(color: color)),
      trailing: s.state == BillState.paid
          ? null
          : Text(
              b.amountSen > 0 ? showRm(b.amountSen) : tr('varies', 'berubah'),
            ),
      onTap: () => s.state == BillState.paid
          ? _go(EntryEditScreen(entry: s.payments.last))
          : _go(
              EntryEditScreen(
                payBill: b,
                // Paying a past month's bill: date it in that month.
                presetTime: sameMonthAsNow(_month)
                    ? null
                    : DateTime(_month.year, _month.month, s.dueDate.day, 12),
              ),
            ),
      onLongPress: () => _edit(book, b),
    );
  }

  bool sameMonthAsNow(DateTime m) {
    final now = DateTime.now();
    return m.year == now.year && m.month == now.month;
  }

  /// Add or edit a bill (long-press a bill to edit it).
  Future<void> _edit(CashBook book, CashBill? bill) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _BillForm(book: book, bill: bill),
    );
    if (saved == true && mounted) setState(() {});
  }

  Future<void> _suggest(CashBook book) async {
    final found = suggestBills(book.entries, book.bills, DateTime.now());
    if (!mounted) return;
    if (found.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'No repeating monthly payments found in the last 4 months.',
              'Tiada bayaran bulanan berulang dalam 4 bulan lepas.',
            ),
          ),
        ),
      );
      return;
    }
    final picked = {for (var i = 0; i < found.length; i++) i};
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: Text(tr('Monthly payments found', 'Bayaran bulanan dijumpai')),
          content: SizedBox(
            width: double.maxFinite,
            child: _sunkList(c, [
              for (var i = 0; i < found.length; i++)
                CheckboxListTile(
                  value: picked.contains(i),
                  onChanged: (v) =>
                      setD(() => v! ? picked.add(i) : picked.remove(i)),
                  title: Text(
                    '${book.categoryById(found[i].categoryId)?.name ?? '?'} › ${found[i].sub}',
                  ),
                  subtitle: Text(
                    '~${showRm(found[i].typicalSen)} · '
                    '${tr('around day', 'sekitar hari')} ${found[i].typicalDay} · '
                    '${found[i].months}/4 ${tr('months', 'bulan')}',
                  ),
                ),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(tr('Cancel', 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(tr('Add', 'Tambah')),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    var order = book.bills.length;
    for (final i in picked.toList()..sort()) {
      final f = found[i];
      await book.putBill(
        CashBill(
          name: f.sub,
          categoryId: f.categoryId,
          sub: f.sub,
          amountSen: f.typicalSen,
          dueDay: f.typicalDay,
          accountId: f.accountId,
          order: order++,
        ),
      );
    }
  }
}

/// A short scrolling list: in a sunk card with thin lines between rows in
/// Slate, a plain list in Wood.
Widget _sunkList(BuildContext context, List<Widget> rows) {
  if (!AppLook.of(context).sunken) {
    return ListView(shrinkWrap: true, children: rows);
  }
  return SunkCard(
    margin: EdgeInsets.zero,
    child: ListView(
      shrinkWrap: true,
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
          rows[i],
        ],
      ],
    ),
  );
}

/// Bottom sheet to add or edit one bill.
class _BillForm extends StatefulWidget {
  final CashBook book;
  final CashBill? bill;
  const _BillForm({required this.book, this.bill});

  @override
  State<_BillForm> createState() => _BillFormState();
}

class _BillFormState extends State<_BillForm> {
  /// Slate: the fields sit in one sunk card with room between them (filled
  /// boxes would touch otherwise). Wood: as before.
  List<Widget> _fieldsBox(BuildContext context, List<Widget> fields) {
    if (!AppLook.of(context).sunken) return fields;
    return [
      const SizedBox(height: 12),
      SunkCard(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < fields.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                fields[i],
              ],
            ],
          ),
        ),
      ),
    ];
  }

  late final _name = TextEditingController(text: widget.bill?.name ?? '');
  late final _amount = TextEditingController(
    text: (widget.bill?.amountSen ?? 0) > 0
        ? formatRm(
            widget.bill!.amountSen,
            withSymbol: false,
          ).replaceAll(',', '')
        : '',
  );
  late int _dueDay = widget.bill?.dueDay ?? 1;
  late String? _categoryId = widget.bill?.categoryId;
  late String _sub = widget.bill?.sub ?? '';
  late String? _accountId = widget.bill?.accountId;
  String _error = '';

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _categoryId == null) {
      setState(
        () => _error = tr(
          'Name and category are needed',
          'Nama dan kategori diperlukan',
        ),
      );
      return;
    }
    final sen = _amount.text.trim().isEmpty ? 0 : (parseRm(_amount.text) ?? -1);
    if (sen < 0) {
      setState(
        () => _error = tr(
          'Amount like 120.50, or empty if it varies',
          'Jumlah seperti 120.50, atau kosong jika berubah',
        ),
      );
      return;
    }
    final b = widget.bill;
    await widget.book.putBill(
      b == null
          ? CashBill(
              name: _name.text.trim(),
              categoryId: _categoryId!,
              sub: _sub,
              amountSen: sen,
              dueDay: _dueDay,
              accountId: _accountId,
              order: widget.book.bills.length,
            )
          : b.copyWith(
              name: _name.text.trim(),
              categoryId: _categoryId,
              sub: _sub,
              amountSen: sen,
              dueDay: _dueDay,
              accountId: _accountId,
            ),
    );
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    await widget.book.putBill(widget.bill!.copyWith(deleted: true));
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final cats = book.categories(income: false);
    final cat = book.categoryById(_categoryId);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.bill == null
                  ? tr('New monthly payment', 'Bayaran bulanan baru')
                  : tr('Edit monthly payment', 'Ubah bayaran bulanan'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            ..._fieldsBox(context, [
              TextField(
                controller: _name,
                decoration: InputDecoration(
                  labelText: tr('Name, e.g. TNB', 'Nama, cth. TNB'),
                ),
              ),
              DropdownButtonFormField<String>(
                initialValue: cats.any((c) => c.id == _categoryId)
                    ? _categoryId
                    : null,
                decoration: InputDecoration(
                  labelText: tr('Category', 'Kategori'),
                ),
                items: [
                  for (final c in cats)
                    DropdownMenuItem(
                      value: c.id,
                      child: Text('${c.emoji} ${c.name}'),
                    ),
                ],
                onChanged: (v) => setState(() {
                  _categoryId = v;
                  _sub = '';
                }),
              ),
              if (cat != null && cat.subs.isNotEmpty)
                DropdownButtonFormField<String>(
                  key: ValueKey(cat.id),
                  initialValue: cat.subs.contains(_sub) ? _sub : '',
                  decoration: InputDecoration(
                    labelText: tr('Subcategory', 'Subkategori'),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: Text(tr('(none)', '(tiada)')),
                    ),
                    for (final s in cat.subs)
                      DropdownMenuItem(value: s, child: Text(s)),
                  ],
                  onChanged: (v) => setState(() => _sub = v ?? ''),
                ),
              TextField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: tr(
                    'Usual amount (empty = varies)',
                    'Jumlah biasa (kosong = berubah)',
                  ),
                  prefixText: 'RM ',
                ),
              ),
              DropdownButtonFormField<int>(
                initialValue: _dueDay,
                decoration: InputDecoration(
                  labelText: tr(
                    'Due day of the month',
                    'Hari tarikh akhir setiap bulan',
                  ),
                ),
                items: [
                  for (var d = 1; d <= 31; d++)
                    DropdownMenuItem(value: d, child: Text('$d')),
                ],
                onChanged: (v) => setState(() => _dueDay = v ?? 1),
              ),
              DropdownButtonFormField<String>(
                initialValue: book.accounts.any((a) => a.id == _accountId)
                    ? _accountId
                    : null,
                decoration: InputDecoration(
                  labelText: tr('Pay from (optional)', 'Bayar dari (pilihan)'),
                ),
                items: [
                  for (final a in book.accounts)
                    DropdownMenuItem(value: a.id, child: Text(a.name)),
                ],
                onChanged: (v) => setState(() => _accountId = v),
              ),
            ]),
            if (_error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (widget.bill != null)
                  TextButton(
                    onPressed: _delete,
                    child: Text(tr('Delete', 'Padam')),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: _save,
                  child: Text(tr('Save', 'Simpan')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
