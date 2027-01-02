import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../../../app/look.dart';
import '../logic/amount_mask.dart';
import '../logic/cash_summary.dart';
import '../logic/money.dart';
import '../models/cash_models.dart';
import '../services/cash_book.dart';
import 'cash_home_screen.dart' show expenseColor, incomeColor;
import 'entry_edit_screen.dart';
import 'no_receipt_mark.dart';

/// One account's transactions, month by month: money in and out, and the
/// balance after each entry (like a bank passbook). Pops 'edit' when the
/// pencil is tapped, so the accounts list can open its edit dialog.
class AccountScreen extends StatefulWidget {
  final CashAccount account;
  const AccountScreen({super.key, required this.account});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  CashBook? _book;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void initState() {
    super.initState();
    CashBook.open().then((b) {
      if (!mounted) return;
      // Open on the month of the latest entry (an old account may have
      // nothing this month).
      final lines = accountLedger(widget.account, b.entries);
      setState(() {
        _book = b;
        if (lines.isNotEmpty &&
            inMonthOf(lines.first.entry.time).isBefore(_month)) {
          _month = inMonthOf(lines.first.entry.time);
        }
      });
    });
  }

  static DateTime inMonthOf(DateTime t) => DateTime(t.year, t.month);

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.account.name),
        actions: [
          IconButton(
            tooltip: tr('Edit account', 'Ubah akaun'),
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.pop(context, 'edit'),
          ),
        ],
      ),
      body: book == null
          ? const Center(child: CircularProgressIndicator())
          : ListenableBuilder(
              listenable: Listenable.merge([book.changes, AmountMask.hidden]),
              builder: (context, _) => _body(book),
            ),
    );
  }

  Widget _body(CashBook book) {
    final theme = Theme.of(context);
    final acc = book.accountById(widget.account.id) ?? widget.account;
    final all = accountLedger(acc, book.entries);
    final lines = [
      for (final l in all)
        if (inMonthOf(l.entry.time) == _month) l,
    ];
    final inSen = lines
        .where((l) => l.signedSen > 0)
        .fold(0, (s, l) => s + l.signedSen);
    final outSen = lines
        .where((l) => l.signedSen < 0)
        .fold(0, (s, l) => s - l.signedSen);
    // Balance at the end of the shown month.
    final endOfMonth = all
        .firstWhere(
          (l) => !inMonthOf(l.entry.time).isAfter(_month),
          orElse: () => (
            entry: CashEntry(
              type: EntryType.income,
              amountSen: 0,
              accountId: acc.id,
              time: DateTime(1900),
            ),
            signedSen: 0,
            balanceSen: acc.openingSen,
          ),
        )
        .balanceSen;

    // Group the month's lines by day (newest first).
    final days = <DateTime, List<LedgerLine>>{};
    for (final l in lines) {
      final t = l.entry.time;
      days.putIfAbsent(DateTime(t.year, t.month, t.day), () => []).add(l);
    }

    // Slate: balance, month totals and each day sit in sunk cards.
    final sunk = AppLook.of(context).sunken;
    Widget box(Widget child, {EdgeInsets? pad}) => sunk
        ? SunkCard(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: pad == null ? child : Padding(padding: pad, child: child),
          )
        : child;

    return ListView(
      padding: EdgeInsets.only(top: sunk ? 8 : 0, bottom: 32),
      children: [
        box(
          ListTile(
            title: Text(tr('Balance now', 'Baki sekarang')),
            trailing: Text(
              showRm(balanceOf(acc, book.entries)),
              style: theme.textTheme.titleMedium,
            ),
          ),
        ),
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
        box(
          pad: const EdgeInsets.symmetric(vertical: 12),
          Row(
            children: [
              _total(tr('In', 'Masuk'), inSen, incomeColor),
              _total(tr('Out', 'Keluar'), outSen, expenseColor),
              _total(tr('End of month', 'Akhir bulan'), endOfMonth, null),
            ],
          ),
        ),
        if (!sunk) const Divider(height: 16),
        if (lines.isEmpty)
          Padding(
            padding: const EdgeInsets.all(48),
            child: Center(
              child: Text(tr('No entries this month', 'Tiada rekod bulan ini')),
            ),
          ),
        for (final d in days.entries)
          if (sunk)
            box(
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Row(
                      children: [
                        Text('${d.key.day}', style: theme.textTheme.titleLarge),
                        const SizedBox(width: 8),
                        Text(
                          '${dayShort(d.key)}  ${d.key.month}.${d.key.year}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (var i = 0; i < d.value.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 1, indent: 16, endIndent: 16),
                    _line(book, acc, d.value[i]),
                  ],
                  const SizedBox(height: 4),
                ],
              ),
            )
          else ...[
            Container(
              color: theme.colorScheme.surfaceContainerHighest,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  Text('${d.key.day}', style: theme.textTheme.titleLarge),
                  const SizedBox(width: 8),
                  Text('${dayShort(d.key)}  ${d.key.month}.${d.key.year}'),
                ],
              ),
            ),
            for (final l in d.value) _line(book, acc, l),
          ],
      ],
    );
  }

  Widget _total(String label, int sen, Color? color) => Expanded(
    child: Column(
      children: [
        Text(label),
        Text(
          showRm(sen, withSymbol: false),
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: color),
        ),
      ],
    ),
  );

  Widget _line(CashBook book, CashAccount acc, LedgerLine l) {
    final e = l.entry;
    final String title;
    if (e.isTransfer) {
      final other = e.toAccountId == acc.id
          ? book.accountById(e.accountId)?.name ?? '?'
          : book.accountById(e.toAccountId)?.name ?? '?';
      title = e.toAccountId == acc.id
          ? '🔁 ${tr('From', 'Dari')} $other'
          : '🔁 ${tr('To', 'Ke')} $other';
    } else {
      final c = book.categoryById(e.categoryId);
      title =
          '${c?.emoji ?? '💸'} ${c?.name ?? '?'}${e.sub.isEmpty ? '' : ' · ${e.sub}'}';
    }
    final inMoney = l.signedSen > 0;
    return ListTile(
      dense: true,
      title: EntryTitle(title, e),
      subtitle: e.note.isEmpty ? null : Text(e.note),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '${inMoney ? '+' : '−'}${showRm(l.signedSen.abs())}',
            style: TextStyle(
              color: inMoney ? incomeColor : expenseColor,
              fontSize: 15,
            ),
          ),
          Text(
            showRm(l.balanceSen),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => EntryEditScreen(entry: e)),
      ),
    );
  }
}
