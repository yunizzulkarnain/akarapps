import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';

import '../logic/bills.dart';
import '../logic/cash_summary.dart';
import '../logic/amount_mask.dart';
import '../logic/money.dart';
import '../models/cash_models.dart';
import '../services/cash_book.dart';
import '../../../app/about_screen.dart';
import '../../../app/language_picker.dart';
import '../cloud/cash_cloud.dart';
import '../cloud/cash_inbox.dart';
import 'inbox_screen.dart';
import 'accounts_screen.dart';
import 'categories_screen.dart';
import 'cloud_screen.dart';
import 'entry_edit_screen.dart';
import 'import_screen.dart';
import 'bills_screen.dart';
import 'search_screen.dart';
import 'stats_screen.dart';

const incomeColor = Color(0xFF4A90E2); // blue, like most money apps
const expenseColor = Color(0xFFE5534B); // red

/// AkarCash main screen: one month of entries grouped by day,
/// with income / spending / net totals on top.
class CashHomeScreen extends StatefulWidget {
  const CashHomeScreen({super.key});

  @override
  State<CashHomeScreen> createState() => _CashHomeScreenState();
}

class _CashHomeScreenState extends State<CashHomeScreen> {
  CashBook? _book;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  int _tab = 0; // bottom bar: 0 entries, 1 accounts, 2 categories

  @override
  void initState() {
    super.initState();
    CashBook.open().then((b) async {
      await CashCloud.instance.load();
      if (!mounted) return;
      setState(() => _book = b);
      // Sync on open, and a few seconds after every change.
      CashCloud.instance.attach(b);
      CashCloud.instance.syncNow(b).then((_) {
        if (mounted) setState(() {});
      });
      if (!kIsWeb) CashInbox.instance.refreshQuietly();
    });
  }

  /// Opens another screen, then redraws (data may have changed there).
  Future<void> _go(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) setState(() {});
  }

  void _shiftMonth(int by) =>
      setState(() => _month = DateTime(_month.year, _month.month + by));

  @override
  Widget build(BuildContext context) {
    final book = _book;
    // Bottom bar: Transactions, Accounts, Categories. The other two tabs
    // are their own screens (with their own top bar).
    final bottomBar = NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (i) => setState(() => _tab = i),
      height: 64,
      destinations: [
        NavigationDestination(
          icon: const Icon(Icons.receipt_long_outlined),
          selectedIcon: const Icon(Icons.receipt_long),
          label: tr('Transactions', 'Transaksi'),
        ),
        NavigationDestination(
          icon: const Icon(Icons.account_balance_wallet_outlined),
          selectedIcon: const Icon(Icons.account_balance_wallet),
          label: tr('Accounts', 'Akaun'),
        ),
        NavigationDestination(
          icon: const Icon(Icons.category_outlined),
          selectedIcon: const Icon(Icons.category),
          label: tr('Categories', 'Kategori'),
        ),
      ],
    );
    if (_tab != 0) {
      return Scaffold(
        body: _tab == 1 ? const AccountsScreen() : const CategoriesScreen(),
        bottomNavigationBar: bottomBar,
      );
    }
    return Scaffold(
      bottomNavigationBar: bottomBar,
      appBar: AppBar(
        title: const Text('AkarCash'),
        actions: [
          if (!kIsWeb)
            ValueListenableBuilder(
              valueListenable: CashInbox.instance.count,
              builder: (context, n, _) => IconButton(
                tooltip: tr('Statements', 'Penyata'),
                icon: Badge(
                  isLabelVisible: n > 0,
                  label: Text('$n'),
                  child: const Icon(Icons.inbox_outlined),
                ),
                onPressed: () => _go(const InboxScreen()),
              ),
            ),
          IconButton(
            tooltip: tr('Search', 'Cari'),
            icon: const Icon(Icons.search),
            onPressed: () => _go(const SearchScreen()),
          ),
          IconButton(
            tooltip: tr('Stats', 'Statistik'),
            icon: const Icon(Icons.pie_chart_outline),
            onPressed: () => _go(const StatsScreen()),
          ),
          PopupMenuButton<String>(
            onSelected: (v) => v == 'lang'
                ? pickLanguage(context)
                : _go(switch (v) {
                    'cloud' => const CloudScreen(),
                    'about' => const AboutScreen(),
                    'bills' => BillsScreen(month: _month),
                    _ => const ImportScreen(),
                  }),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'lang',
                child: Text(tr('Language', 'Bahasa')),
              ),
              PopupMenuItem(
                value: 'cloud',
                child: Text(tr('Cloud & Sync', 'Awan & Sync')),
              ),
              PopupMenuItem(
                value: 'import',
                child: Text(
                  tr('Import from Money Manager', 'Import dari Money Manager'),
                ),
              ),
              PopupMenuItem(
                value: 'bills',
                child: Text(tr('Monthly payments', 'Bayaran bulanan')),
              ),
              PopupMenuItem(
                value: 'about',
                child: Text(tr('About', 'Tentang')),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Eye: hide or show amounts (remembered).
          ValueListenableBuilder(
            valueListenable: AmountMask.hidden,
            builder: (context, hidden, _) => FloatingActionButton.small(
              heroTag: 'eye',
              tooltip: hidden
                  ? tr('Show amounts', 'Tunjuk jumlah')
                  : tr('Hide amounts', 'Sorok jumlah'),
              onPressed: AmountMask.toggle,
              child: Icon(hidden ? Icons.visibility_off : Icons.visibility),
            ),
          ),
          const SizedBox(width: 12),
          FloatingActionButton(
            heroTag: 'add',
            tooltip: tr('Add', 'Tambah'),
            onPressed: book == null ? null : () => _go(const EntryEditScreen()),
            child: const Icon(Icons.add),
          ),
        ],
      ),
      body: book == null
          ? const Center(child: CircularProgressIndicator())
          // Redraw after any save: here, from the widget, or from sync.
          : ListenableBuilder(
              // Data changes and the eye button redraw only this list.
              listenable: Listenable.merge([book.changes, AmountMask.hidden]),
              builder: (context, _) => _body(book),
            ),
    );
  }

  /// Swipe down: sync with the cloud (if set up), then redraw.
  Future<void> _refresh(CashBook book) async {
    await CashCloud.instance.syncNow(book);
    if (mounted) setState(() {});
  }

  Widget _body(CashBook book) {
    // The web keeps nothing on the device: data comes from the cloud,
    // so it needs sign-in and the notes password first.
    final cloud = CashCloud.instance;
    if (kIsWeb && (!cloud.loggedIn || !cloud.hasNotesKey)) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr(
                  'Sign in and enter your notes password to see your data.',
                  'Log masuk dan masukkan kata laluan nota untuk lihat data anda.',
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  await _go(const CloudScreen());
                  await _refresh(book);
                },
                child: Text(tr('Cloud & Sync', 'Awan & Sync')),
              ),
            ],
          ),
        ),
      );
    }
    if (kIsWeb && book.entries.isEmpty && cloud.status.value == 'Sync...') {
      return const Center(child: CircularProgressIndicator());
    }
    final monthEntries = inMonth(book.entries, _month).toList();
    final totals = totalsOf(monthEntries);
    final days = groupByDay(monthEntries);
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: () => _shiftMonth(-1),
            ),
            Text(
              monthLabel(_month),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: () => _shiftMonth(1),
            ),
          ],
        ),
        Row(
          children: [
            _total(tr('Income', 'Masuk'), totals.incomeSen, incomeColor),
            _total(tr('Expense', 'Keluar'), totals.expenseSen, expenseColor),
            _total(tr('Net', 'Baki'), totals.netSen, null),
          ],
        ),
        _inboxCard(),
        _billsCard(book),
        const Divider(height: 16),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _refresh(book),
            child: ListView(
              // Always scrollable, so swipe-down works on short lists too.
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                if (days.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(48),
                    child: Center(
                      child: Text(
                        tr('No entries this month', 'Tiada rekod bulan ini'),
                      ),
                    ),
                  ),
                for (final d in days) ..._day(book, d.key, d.value),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// "Inbox: 2 to check" while statements wait; hidden when empty.
  Widget _inboxCard() {
    if (kIsWeb) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: CashInbox.instance.count,
      builder: (context, n, _) => n == 0
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.inbox,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: Text(
                    tr('Statements: $n to check', 'Penyata: $n untuk disemak'),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _go(const InboxScreen()),
                ),
              ),
            ),
    );
  }

  /// "Bills: 5 of 8 paid" for the shown month, with overdue ones in red.
  /// Hidden until the first bill is added (menu > Bills).
  Widget _billsCard(CashBook book) {
    if (book.bills.isEmpty) return const SizedBox.shrink();
    final list = billsForMonth(
      book.bills,
      book.entries,
      _month,
      DateTime.now(),
    );
    final paid = list.where((s) => s.state == BillState.paid).length;
    final overdue = list.where((s) => s.state == BillState.overdue).length;
    final theme = Theme.of(context);
    final done = paid == list.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          dense: true,
          leading: Icon(
            done ? Icons.check_circle : Icons.receipt_long,
            color: done
                ? Colors.green
                : overdue > 0
                ? expenseColor
                : theme.colorScheme.primary,
          ),
          title: Text(
            tr(
              'Monthly payments: $paid of ${list.length} paid',
              'Bayaran bulanan: $paid daripada ${list.length} dibayar',
            ),
          ),
          subtitle: overdue > 0
              ? Text(
                  tr('$overdue overdue', '$overdue lewat'),
                  style: const TextStyle(color: expenseColor),
                )
              : null,
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _go(BillsScreen(month: _month)),
        ),
      ),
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

  List<Widget> _day(CashBook book, DateTime day, List<CashEntry> list) {
    final t = totalsOf(list);
    final theme = Theme.of(context);
    return [
      Container(
        color: theme.colorScheme.surfaceContainerHighest,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            Text('${day.day}', style: theme.textTheme.titleLarge),
            const SizedBox(width: 8),
            Text('${dayShort(day)}  ${day.month}.${day.year}'),
            const Spacer(),
            Text(
              showRm(t.incomeSen),
              style: const TextStyle(color: incomeColor),
            ),
            const SizedBox(width: 16),
            Text(
              showRm(t.expenseSen),
              style: const TextStyle(color: expenseColor),
            ),
          ],
        ),
      ),
      for (final e in list) _entryTile(book, e),
    ];
  }

  Widget _entryTile(CashBook book, CashEntry e) {
    final account = book.accountById(e.accountId)?.name ?? '?';
    final String title;
    final String where;
    if (e.isTransfer) {
      title = '🔁 ${tr('Transfer', 'Pindah')}';
      where = '$account → ${book.accountById(e.toAccountId)?.name ?? '?'}';
    } else {
      final c = book.categoryById(e.categoryId);
      title = '${c?.emoji ?? '💸'} ${c?.name ?? '?'}';
      where = account;
    }
    final color = e.isIncome
        ? incomeColor
        : e.isExpense
        ? expenseColor
        : null;
    return ListTile(
      dense: true,
      title: Text(
        '${e.sub.isEmpty ? title : '$title · ${e.sub}'}'
        '${e.files.isEmpty ? '' : '  📎'}',
      ),
      subtitle: Text(e.note.isEmpty ? where : '${e.note}\n$where'),
      isThreeLine: e.note.isNotEmpty,
      trailing: Text(
        showRm(e.amountSen),
        style: TextStyle(color: color, fontSize: 15),
      ),
      onTap: () => _go(EntryEditScreen(entry: e)),
    );
  }
}
