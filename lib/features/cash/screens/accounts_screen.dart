import 'package:material_ui/material_ui.dart';

import '../logic/cash_summary.dart';
import '../logic/money.dart';
import '../models/cash_models.dart';
import '../services/cash_book.dart';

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
        title: Text(a == null ? 'Akaun baru' : 'Ubah akaun'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Nama'),
            ),
            TextField(
              controller: group,
              decoration: const InputDecoration(
                labelText: 'Kumpulan (Tunai, Bank, Simpanan...)',
              ),
            ),
            TextField(
              controller: opening,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Baki permulaan (RM)',
              ),
            ),
          ],
        ),
        actions: [
          if (a != null)
            TextButton(
              onPressed: () => Navigator.pop(c, 'delete'),
              child: const Text('Padam'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, 'save'),
            child: const Text('Simpan'),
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
      appBar: AppBar(title: const Text('Akaun')),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Akaun baru',
        onPressed: book == null ? null : () => _edit(null),
        child: const Icon(Icons.add),
      ),
      body: book == null
          ? const Center(child: CircularProgressIndicator())
          : _list(book),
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
    return ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        ListTile(
          title: const Text('Jumlah semua akaun'),
          trailing: Text(
            formatRm(sumOf(book.accounts)),
            style: theme.textTheme.titleMedium,
          ),
        ),
        for (final g in groups.entries) ...[
          Container(
            color: theme.colorScheme.surfaceContainerHighest,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Text(g.key, style: theme.textTheme.labelLarge),
                const Spacer(),
                Text(formatRm(sumOf(g.value))),
              ],
            ),
          ),
          for (final a in g.value)
            ListTile(
              title: Text(a.name),
              trailing: Text(formatRm(balanceOf(a, entries))),
              onTap: () => _edit(a),
            ),
        ],
      ],
    );
  }
}
