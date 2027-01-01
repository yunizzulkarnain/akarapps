import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../../../app/look.dart';

import '../logic/cash_summary.dart';
import '../logic/amount_mask.dart';
import '../logic/money.dart';
import '../models/cash_models.dart';
import '../services/cash_book.dart';
import 'account_screen.dart';

/// All accounts with their current balance, grouped (Tunai, Bank, Simpanan...).
class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  CashBook? _book;

  @override
  void initState() {
    super.initState();
    CashBook.open().then((b) => setState(() => _book = b));
  }

  Future<void> _edit(CashAccount? a) async {
    final book = _book!;
    final name = TextEditingController(text: a?.name ?? '');
    final group = TextEditingController(text: a?.group ?? 'Bank');
    final opening = TextEditingController(
      text: a == null
          ? ''
          : formatRm(a.openingSen, withSymbol: false).replaceAll(',', ''),
    );
    final result = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          a == null
              ? tr('New account', 'Akaun baru')
              : tr('Edit account', 'Ubah akaun'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: InputDecoration(labelText: tr('Name', 'Nama')),
            ),
            TextField(
              controller: group,
              decoration: InputDecoration(
                labelText: tr(
                  'Group (Cash, Bank, Savings...)',
                  'Kumpulan (Tunai, Bank, Simpanan...)',
                ),
              ),
            ),
            TextField(
              controller: opening,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: InputDecoration(
                labelText: tr('Opening balance (RM)', 'Baki permulaan (RM)'),
              ),
            ),
          ],
        ),
        actions: [
          if (a != null)
            TextButton(
              onPressed: () => Navigator.pop(c, 'delete'),
              child: Text(tr('Delete', 'Padam')),
            ),
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(tr('Cancel', 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, 'save'),
            child: Text(tr('Save', 'Simpan')),
          ),
        ],
      ),
    );
    if (result == 'delete') {
      await book.putAccount(a!.copyWith(deleted: true));
    } else if (result == 'save' && name.text.trim().isNotEmpty) {
      // Opening balance may be negative (e.g. a credit card).
      final raw = opening.text.trim();
      final neg = raw.startsWith('-');
      final sen = parseRm(neg ? raw.substring(1) : raw) ?? 0;
      final openingSen = neg ? -sen : sen;
      await book.putAccount(
        a == null
            ? CashAccount(
                name: name.text.trim(),
                group: group.text.trim().isEmpty ? 'Bank' : group.text.trim(),
                openingSen: openingSen,
                order: book.accounts.length,
              )
            : a.copyWith(
                name: name.text.trim(),
                group: group.text.trim(),
                openingSen: openingSen,
              ),
      );
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Accounts', 'Akaun'))),
      floatingActionButton: FloatingActionButton(
        tooltip: tr('New account', 'Akaun baru'),
        onPressed: book == null ? null : () => _edit(null),
        child: const Icon(Icons.add),
      ),
      body: book == null
          ? const Center(child: CircularProgressIndicator())
          : ListenableBuilder(
              listenable: Listenable.merge([book.changes, AmountMask.hidden]),
              builder: (context, _) => _list(book),
            ),
    );
  }

  Widget _list(CashBook book) {
    final entries = book.entries;
    final groups = <String, List<CashAccount>>{};
    for (final a in book.accounts) {
      groups.putIfAbsent(a.group, () => []).add(a);
    }
    int sumOf(Iterable<CashAccount> list) =>
        list.fold(0, (s, a) => s + balanceOf(a, entries));
    final theme = Theme.of(context);
    Widget tile(CashAccount a) => ListTile(
      title: Text(a.name),
      trailing: Text(showRm(balanceOf(a, entries))),
      // Tap: its transactions. Long-press (or the pencil there): edit.
      onTap: () async {
        final r = await Navigator.push<String>(
          context,
          MaterialPageRoute(builder: (_) => AccountScreen(account: a)),
        );
        if (r == 'edit' && mounted) await _edit(a);
      },
      onLongPress: () => _edit(a),
    );
    final total = ListTile(
      title: Text(tr('Total of all accounts', 'Jumlah semua akaun')),
      trailing: Text(
        showRm(sumOf(book.accounts)),
        style: theme.textTheme.titleMedium,
      ),
    );

    // Slate: the total and each group sit in their own sunk card.
    if (AppLook.of(context).sunken) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
        children: [
          SunkCard(margin: const EdgeInsets.only(bottom: 12), child: total),
          for (final g in groups.entries)
            SunkCard(
              margin: const EdgeInsets.only(bottom: 12),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                    child: Row(
                      children: [
                        Text(
                          g.key,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          showRm(sumOf(g.value)),
                          style: theme.textTheme.labelLarge,
                        ),
                      ],
                    ),
                  ),
                  for (var i = 0; i < g.value.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 1, indent: 16, endIndent: 16),
                    tile(g.value[i]),
                  ],
                  const SizedBox(height: 4),
                ],
              ),
            ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        total,
        for (final g in groups.entries) ...[
          Container(
            color: theme.colorScheme.surfaceContainerHighest,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Text(g.key, style: theme.textTheme.labelLarge),
                const Spacer(),
                Text(showRm(sumOf(g.value))),
              ],
            ),
          ),
          for (final a in g.value) tile(a),
        ],
      ],
    );
  }
}
