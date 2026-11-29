import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';

import '../models/cash_models.dart';
import '../services/cash_book.dart';

/// Add, rename or delete categories and their subcategories.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  CashBook? _book;

  @override
  void initState() {
    super.initState();
    CashBook.open().then((b) => setState(() => _book = b));
  }

  Future<void> _edit(CashCategory? c, bool income) async {
    final book = _book!;
    final name = TextEditingController(text: c?.name ?? '');
    final emoji = TextEditingController(text: c?.emoji ?? '💸');
    final subs = TextEditingController(text: c?.subs.join(', ') ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          c == null
              ? tr('New category', 'Kategori baru')
              : tr('Edit category', 'Ubah kategori'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: InputDecoration(labelText: tr('Name', 'Nama')),
            ),
            TextField(
              controller: emoji,
              decoration: InputDecoration(
                labelText: tr('Emoji (for the widget)', 'Emoji (untuk widget)'),
              ),
            ),
            TextField(
              controller: subs,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: tr(
                  'Subcategories, separated by commas',
                  'Subkategori, asingkan dengan koma',
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (c != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'delete'),
              child: Text(tr('Delete', 'Padam')),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancel', 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: Text(tr('Save', 'Simpan')),
          ),
        ],
      ),
    );
    final subList = subs.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final e = emoji.text.trim().isEmpty ? '💸' : emoji.text.trim();
    if (result == 'delete') {
      // Old entries keep showing the name; it is only hidden from pickers.
      await book.putCategory(c!.copyWith(deleted: true));
    } else if (result == 'save' && name.text.trim().isNotEmpty) {
      await book.putCategory(
        c == null
            ? CashCategory(
                name: name.text.trim(),
                isIncome: income,
                emoji: e,
                subs: subList,
                order: book.categories(income: income).length,
              )
            : c.copyWith(name: name.text.trim(), emoji: e, subs: subList),
      );
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return DefaultTabController(
      length: 2,
      child: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: Text(tr('Categories', 'Kategori')),
            bottom: TabBar(
              tabs: [
                Tab(text: tr('Expense', 'Keluar')),
                Tab(text: tr('Income', 'Masuk')),
              ],
            ),
          ),
          floatingActionButton: FloatingActionButton(
            tooltip: tr('New category', 'Kategori baru'),
            onPressed: book == null
                ? null
                : () =>
                      _edit(null, DefaultTabController.of(context).index == 1),
            child: const Icon(Icons.add),
          ),
          body: book == null
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  children: [
                    for (final income in [false, true])
                      ListView(
                        padding: const EdgeInsets.only(bottom: 88),
                        children: [
                          for (final c in book.categories(income: income))
                            ListTile(
                              leading: Text(
                                c.emoji,
                                style: const TextStyle(fontSize: 22),
                              ),
                              title: Text(c.name),
                              subtitle: c.subs.isEmpty
                                  ? null
                                  : Text(c.subs.join(', ')),
                              onTap: () => _edit(c, income),
                            ),
                        ],
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
