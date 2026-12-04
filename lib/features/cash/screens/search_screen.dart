import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../logic/amount_mask.dart';
import '../logic/cash_summary.dart';
import '../logic/pattern.dart';
import '../models/cash_models.dart';
import '../services/cash_book.dart';
import 'cash_home_screen.dart' show expenseColor, incomeColor;
import 'entry_edit_screen.dart';
import 'pattern_screen.dart';

/// Search every month: note, description, category, subcategory, account
/// or amount. "See pattern" opens the results as one habit.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _q = TextEditingController();
  CashBook? _book;

  @override
  void initState() {
    super.initState();
    CashBook.open().then((b) => setState(() => _book = b));
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  List<CashEntry> _results(CashBook book) => searchEntries(
    book.entries,
    _q.text,
    categoryName: (id) => book.categoryById(id)?.name ?? '',
    accountName: (id) => book.accountById(id)?.name ?? '',
  );

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _q,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: tr(
              'Search note, category, account, amount',
              'Cari nota, kategori, akaun, jumlah',
            ),
            border: InputBorder.none,
          ),
          onChanged: (_) => setState(() {}),
        ),
        actions: [
          if (_q.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.clear),
              onPressed: () => setState(_q.clear),
            ),
        ],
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
    if (_q.text.trim().length < 2) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          tr(
            'Type at least 2 letters. All words must match, e.g. "malam cimb".',
            'Taip sekurang-kurangnya 2 huruf. Semua perkataan mesti ada, cth. "malam cimb".',
          ),
        ),
      );
    }
    final list = _results(book);
    final totals = totalsOf(list);
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        ListTile(
          title: Text(tr('${list.length} found', '${list.length} dijumpai')),
          subtitle: Text(
            '${tr('Out', 'Keluar')} ${showRm(totals.expenseSen)}  ·  '
            '${tr('In', 'Masuk')} ${showRm(totals.incomeSen)}',
          ),
          trailing: list.length < 2
              ? null
              : FilledButton.tonalIcon(
                  icon: const Icon(Icons.insights),
                  label: Text(tr('See pattern', 'Lihat corak')),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PatternScreen(
                        title: '"${_q.text.trim()}"',
                        entries: [...list],
                      ),
                    ),
                  ),
                ),
        ),
        const Divider(height: 1),
        for (final e in list.take(500)) _tile(book, e),
      ],
    );
  }

  Widget _tile(CashBook book, CashEntry e) {
    final c = book.categoryById(e.categoryId);
    final title = e.isTransfer
        ? '🔁 ${tr('Transfer', 'Pindah')}'
        : '${c?.emoji ?? '💸'} ${c?.name ?? '?'}${e.sub.isEmpty ? '' : ' · ${e.sub}'}';
    final t = e.time;
    return ListTile(
      dense: true,
      title: Text(title),
      subtitle: Text(
        '${t.day}/${t.month}/${t.year} · ${book.accountById(e.accountId)?.name ?? '?'}'
        '${e.note.isEmpty ? '' : '\n${e.note}'}',
      ),
      isThreeLine: e.note.isNotEmpty,
      trailing: Text(
        showRm(e.amountSen),
        style: TextStyle(
          color: e.isIncome
              ? incomeColor
              : e.isExpense
              ? expenseColor
              : null,
        ),
      ),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => EntryEditScreen(entry: e)),
      ),
    );
  }
}
