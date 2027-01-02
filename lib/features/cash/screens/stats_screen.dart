import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../../../app/look.dart';
import '../logic/cash_summary.dart';
import '../logic/amount_mask.dart';
import '../logic/merchants.dart';
import '../logic/pattern.dart';
import '../logic/money.dart';
import '../logic/stats.dart';
import '../models/cash_models.dart';
import '../services/cash_book.dart';
import 'cash_home_screen.dart' show expenseColor, incomeColor;
import 'entry_edit_screen.dart';
import 'no_receipt_mark.dart';
import 'pattern_screen.dart';
import 'ai_chat_screen.dart';

/// A group of rows: a sunk card in themes that use them (Slate), a plain
/// column in the others (Wood), so Wood looks as before.
Widget statsSection(
  BuildContext context,
  List<Widget> children, {
  EdgeInsets padding = const EdgeInsets.symmetric(vertical: 8),
}) {
  final column = Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: children,
  );
  if (!AppLook.of(context).sunken) return column;
  return SunkCard(
    margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
    child: Padding(padding: padding, child: column),
  );
}

/// Chart colours, one per slice (repeats after 10).
const chartColors = [
  Color(0xFFE5534B),
  Color(0xFFF0883E),
  Color(0xFFE3B341),
  Color(0xFFC9D53B),
  Color(0xFF57AB5A),
  Color(0xFF39C5BB),
  Color(0xFF4A90E2),
  Color(0xFF8B6CEF),
  Color(0xFFD16BA5),
  Color(0xFF9E7B5B),
];

Color sliceColor(int i) => chartColors[i % chartColors.length];

/// Insights: totals per category for a week, month or year (donut + list),
/// the last 6 months of income vs expense, and places. Typing in the search
/// bar narrows everything to matching entries (and lists them). Ask AI talks
/// over what is on screen.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  CashBook? _book;
  StatsPeriod _period = StatsPeriod.month;
  DateTime _anchor = DateTime.now();
  bool _income = false;
  DateTime _mMonth = DateTime(DateTime.now().year, DateTime.now().month);
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  bool get _searching => _q.text.trim().length >= 2;

  /// Everything, or only the entries matching the search.
  List<CashEntry> _source(CashBook book) => _searching
      ? searchEntries(
          book.entries,
          _q.text,
          categoryName: (id) => book.categoryById(id)?.name ?? '',
          accountName: (id) => book.accountById(id)?.name ?? '',
        )
      : book.entries;

  /// What the AI gets: the search results as one pattern, or this period.
  void _askAi(CashBook book) {
    final now = DateTime.now();
    final range = periodRange(_period, _anchor);
    final title = _searching
        ? '"${_q.text.trim()}"'
        : '${tr('Insights', 'Wawasan')} · ${_label(range)}';
    final context = _searching
        ? Pattern(_source(book)).summaryForAi(title, now)
        : statsSummaryForAi(
            all: book.entries,
            period: _period,
            anchor: _anchor,
            label: _label(range),
            categoryName: (id) => book.categoryById(id)?.name ?? '?',
          );
    Navigator.push(
      this.context,
      MaterialPageRoute(
        builder: (_) => AiChatScreen(title: title, context: context),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    CashBook.open().then((b) => setState(() => _book = b));
  }

  String _label((DateTime, DateTime) r) {
    final s = r.$1;
    switch (_period) {
      case StatsPeriod.week:
        final e = r.$2.subtract(const Duration(days: 1));
        return '${s.day}.${s.month} – ${e.day}.${e.month}.${e.year}';
      case StatsPeriod.month:
        return monthLabel(s);
      case StatsPeriod.year:
        return '${s.year}';
    }
  }

  String _periodName(StatsPeriod p) => switch (p) {
    StatsPeriod.week => tr('Weekly', 'Mingguan'),
    StatsPeriod.month => tr('Monthly', 'Bulanan'),
    StatsPeriod.year => tr('Yearly', 'Tahunan'),
  };

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('Insights', 'Wawasan')),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(104),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: TextField(
                    controller: _q,
                    textInputAction: TextInputAction.search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _q.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () => setState(_q.clear),
                            ),
                      hintText: tr(
                        'Search note, category, account, amount',
                        'Cari nota, kategori, akaun, jumlah',
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                  ),
                ),
                TabBar(
                  tabs: [
                    Tab(text: tr('Charts', 'Carta')),
                    Tab(text: tr('Merchants', 'Kedai')),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            // A rounded pill that opens a menu (the dropdown looked boxy).
            PopupMenuButton<StatsPeriod>(
              initialValue: _period,
              tooltip: tr('Period', 'Tempoh'),
              onSelected: (p) => setState(() => _period = p),
              itemBuilder: (_) => [
                for (final p in StatsPeriod.values)
                  CheckedPopupMenuItem(
                    value: p,
                    checked: p == _period,
                    child: Text(_periodName(p)),
                  ),
              ],
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_periodName(_period)),
                    const Icon(Icons.arrow_drop_down, size: 20),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
        ),
        // Same place as on the home screen: eye small, main action big.
        floatingActionButton: book == null
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ValueListenableBuilder(
                    valueListenable: AmountMask.hidden,
                    builder: (context, hidden, _) => FloatingActionButton.small(
                      heroTag: 'eye',
                      tooltip: hidden
                          ? tr('Show amounts', 'Tunjuk jumlah')
                          : tr('Hide amounts', 'Sorok jumlah'),
                      onPressed: AmountMask.toggle,
                      child: Icon(
                        hidden ? Icons.visibility_off : Icons.visibility,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FloatingActionButton.extended(
                    heroTag: 'ai',
                    icon: const Icon(Icons.auto_awesome),
                    label: Text(tr('Ask AI', 'Tanya AI')),
                    onPressed: () => _askAi(book),
                  ),
                ],
              ),
        body: book == null
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  ListenableBuilder(
                    // Data changes and the eye button redraw only this list.
                    listenable: Listenable.merge([
                      book.changes,
                      AmountMask.hidden,
                    ]),
                    builder: (context, _) => _body(book),
                  ),
                  ListenableBuilder(
                    listenable: Listenable.merge([
                      book.changes,
                      AmountMask.hidden,
                    ]),
                    builder: (context, _) => _merchants(book),
                  ),
                ],
              ),
      ),
    );
  }

  /// Where the money goes, by place (from notes), over 3 months.
  Widget _merchants(CashBook book) {
    final theme = Theme.of(context);
    final list = merchantStats(_source(book), _mMonth);
    final first = DateTime(_mMonth.year, _mMonth.month - 2);
    final often = list.where((m) => m.smallButOften).toList();
    final top = list.take(30).toList();
    final max = top.isEmpty ? 1 : top.first.totalSen;
    Widget row(MerchantStat m) {
      final cat = book.categoryById(m.categoryId);
      return InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PatternScreen(
              title: m.name,
              entries: entriesForPlace(book.entries, m.name),
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(cat?.emoji ?? '•'),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      m.name,
                      style: theme.textTheme.titleSmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(showRm(m.totalSen)),
                ],
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: m.totalSen / max,
                  minHeight: 6,
                  color: expenseColor,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                tr(
                  '${m.count} times · about ${showRm(m.averageSen)} each · '
                      'by month: ${m.monthSen.map((s) => showRm(s, withSymbol: false)).join(' / ')}',
                  '${m.count} kali · lebih kurang ${showRm(m.averageSen)} setiap kali · '
                      'ikut bulan: ${m.monthSen.map((s) => showRm(s, withSymbol: false)).join(' / ')}',
                ),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: () => setState(
                () => _mMonth = DateTime(_mMonth.year, _mMonth.month - 1),
              ),
            ),
            Text(
              '${monthLabel(first)} – ${monthLabel(_mMonth)}',
              style: theme.textTheme.titleMedium,
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: () => setState(
                () => _mMonth = DateTime(_mMonth.year, _mMonth.month + 1),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            tr(
              'From your notes. "barang dapur · Jaya Grocer" counts for Jaya '
                  'Grocer; checking statements adds these names.',
              'Daripada nota anda. "barang dapur · Jaya Grocer" dikira untuk '
                  'Jaya Grocer; semakan penyata menambah nama ini.',
            ),
            style: theme.textTheme.bodySmall,
          ),
        ),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: Text(
                tr('Nothing repeated yet', 'Belum ada yang berulang'),
              ),
            ),
          ),
        if (often.isNotEmpty) ...[
          if (AppLook.of(context).sunken) const SizedBox(height: 12),
          statsSection(context, [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                tr('Small but often', 'Kecil tapi kerap'),
                style: theme.textTheme.titleSmall,
              ),
            ),
            for (final m in often.take(5)) row(m),
          ]),
          if (!AppLook.of(context).sunken) const Divider(),
        ],
        if (top.isNotEmpty)
          statsSection(context, [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                tr('Where the money goes', 'Ke mana duit pergi'),
                style: theme.textTheme.titleSmall,
              ),
            ),
            for (final m in top) row(m),
          ]),
      ],
    );
  }

  Widget _body(CashBook book) {
    final range = periodRange(_period, _anchor);
    final source = _source(book);
    final entries = inRange(source, range).toList();
    final totals = totalsOf(entries);
    final slices = byCategory(entries, income: _income);
    final whole = _income ? totals.incomeSen : totals.expenseSen;
    final theme = Theme.of(context);
    final sunk = AppLook.of(context).sunken;

    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        if (_searching) statsSection(context, [_searchHeader(source)]),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: () =>
                  setState(() => _anchor = shiftPeriod(_period, _anchor, -1)),
            ),
            Text(_label(range), style: theme.textTheme.titleLarge),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: () =>
                  setState(() => _anchor = shiftPeriod(_period, _anchor, 1)),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: PillTabs<bool>(
            segments: [
              ButtonSegment(
                value: true,
                label: Text(
                  '${tr('Income', 'Masuk')} ${showRm(totals.incomeSen)}',
                ),
              ),
              ButtonSegment(
                value: false,
                label: Text(
                  '${tr('Expense', 'Keluar')} ${showRm(totals.expenseSen)}',
                ),
              ),
            ],
            selected: {_income},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _income = s.first),
          ),
        ),
        const SizedBox(height: 16),
        if (slices.isEmpty)
          Padding(
            padding: const EdgeInsets.all(48),
            child: Center(child: Text(tr('Nothing here yet', 'Tiada data'))),
          )
        else
          statsSection(
            context,
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            [
              SizedBox(
                height: 220,
                child: CustomPaint(
                  painter: DonutPainter([for (final s in slices) s.sen]),
                  child: Center(
                    child: Text(
                      showRm(whole),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < slices.length; i++)
                _sliceTile(book, slices[i], i, whole, range),
            ],
          ),
        if (!sunk) const Divider(height: 32),
        statsSection(
          context,
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                tr('Last 6 months', '6 bulan terakhir'),
                style: theme.textTheme.titleMedium,
              ),
            ),
            _trend(source, range.$1),
          ],
        ),
        if (_searching) ...[
          if (!sunk) const Divider(height: 32),
          () {
            final sorted = entries..sort((a, b) => b.time.compareTo(a.time));
            return statsSection(
              context,
              padding: const EdgeInsets.only(top: 14, bottom: 6),
              [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    tr(
                      '${entries.length} in ${_label(range)}',
                      '${entries.length} dalam ${_label(range)}',
                    ),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                // Slate: thin lines between results, inside the card.
                for (var i = 0; i < sorted.length; i++) ...[
                  if (sunk && i > 0)
                    const Divider(height: 1, indent: 16, endIndent: 16),
                  _entryTile(book, sorted[i]),
                ],
              ],
            );
          }(),
        ],
      ],
    );
  }

  /// Search results in all months: count, totals and See pattern.
  Widget _searchHeader(List<CashEntry> list) {
    final totals = totalsOf(list);
    return ListTile(
      title: Text(
        tr(
          '${list.length} found in all months',
          '${list.length} dijumpai dalam semua bulan',
        ),
      ),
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
    );
  }

  Widget _entryTile(CashBook book, CashEntry e) {
    final c = book.categoryById(e.categoryId);
    final title = e.isTransfer
        ? '🔁 ${tr('Transfer', 'Pindah')}'
        : '${c?.emoji ?? '💸'} ${c?.name ?? '?'}${e.sub.isEmpty ? '' : ' · ${e.sub}'}';
    final t = e.time;
    return ListTile(
      dense: true,
      title: EntryTitle(title, e),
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

  Widget _sliceTile(
    CashBook book,
    Slice s,
    int i,
    int whole,
    (DateTime, DateTime) range,
  ) {
    final c = book.categoryById(s.key);
    return ListTile(
      leading: Container(
        width: 52,
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: sliceColor(i),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          '${percent(s.sen, whole)}%',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      title: Text('${c?.emoji ?? ''} ${c?.name ?? '?'}'),
      trailing: Text(showRm(s.sen)),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CategoryStatsScreen(
            categoryId: s.key,
            period: _period,
            anchor: _anchor,
          ),
        ),
      ),
    );
  }

  Widget _trend(List<CashEntry> source, DateTime periodStart) {
    final months = monthlyTrend(source, periodStart);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        children: [
          SizedBox(
            height: 160,
            child: CustomPaint(
              size: Size.infinite,
              painter: BarsPainter([
                for (final m in months) (m.$2.incomeSen, m.$2.expenseSen),
              ], gridColor: theme.dividerColor),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final m in months)
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        monthLabel(m.$1).split(' ').first,
                        style: theme.textTheme.bodySmall,
                      ),
                      Text(
                        _short(m.$2.incomeSen),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: incomeColor,
                        ),
                      ),
                      Text(
                        _short(m.$2.expenseSen),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: expenseColor,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// 926913 -> "9.3k" (fits under narrow bars).
  String _short(int sen) {
    if (AmountMask.hidden.value) return '•••';
    final rm = sen / 100;
    if (rm >= 1000) return '${(rm / 1000).toStringAsFixed(1)}k';
    return rm.toStringAsFixed(0);
  }
}

/// One category, one period at a time (arrows to move): the total against
/// the period before, the last 6 periods as bars, subcategory totals with
/// their change, then the entries.
class CategoryStatsScreen extends StatefulWidget {
  final String categoryId;
  final StatsPeriod period;
  final DateTime anchor;
  const CategoryStatsScreen({
    super.key,
    required this.categoryId,
    required this.period,
    required this.anchor,
  });

  @override
  State<CategoryStatsScreen> createState() => _CategoryStatsScreenState();
}

class _CategoryStatsScreenState extends State<CategoryStatsScreen> {
  late DateTime _anchor = widget.anchor;

  String _label((DateTime, DateTime) r) {
    final s = r.$1;
    return switch (widget.period) {
      StatsPeriod.week => () {
        final e = r.$2.subtract(const Duration(days: 1));
        return '${s.day}.${s.month} – ${e.day}.${e.month}.${e.year}';
      }(),
      StatsPeriod.month => monthLabel(s),
      StatsPeriod.year => '${s.year}',
    };
  }

  String _short((DateTime, DateTime) r) => switch (widget.period) {
    StatsPeriod.week => '${r.$1.day}.${r.$1.month}',
    StatsPeriod.month => monthLabel(r.$1).split(' ').first,
    StatsPeriod.year => '${r.$1.year}',
  };

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: CashBook.open(),
      builder: (context, snap) {
        final book = snap.data;
        final name = book?.categoryById(widget.categoryId)?.name ?? '';
        final range = periodRange(widget.period, _anchor);
        return Scaffold(
          appBar: AppBar(title: Text('$name · ${_label(range)}')),
          body: book == null
              ? const Center(child: CircularProgressIndicator())
              : ListenableBuilder(
                  listenable: Listenable.merge([
                    book.changes,
                    AmountMask.hidden,
                  ]),
                  builder: (context, _) => _body(context, book),
                ),
        );
      },
    );
  }

  /// "+RM 21.05 vs Dec" / "same as Dec" / "new".
  String _change(int now, int before, String prev) {
    if (before == 0 && now == 0) return '';
    if (before == 0) return tr('new vs $prev', 'baru berbanding $prev');
    final d = now - before;
    if (d == 0) return tr('same as $prev', 'sama seperti $prev');
    final sign = d > 0 ? '+' : '−';
    return tr(
      '$sign${showRm(d.abs())} vs $prev',
      '$sign${showRm(d.abs())} berbanding $prev',
    );
  }

  Widget _body(BuildContext context, CashBook book) {
    final p = widget.period;
    final range = periodRange(p, _anchor);
    final prevRange = periodRange(p, shiftPeriod(p, _anchor, -1));
    final prev = _short(prevRange);
    bool mine(CashEntry e) => e.categoryId == widget.categoryId;
    final entries = inRange(book.entries, range).where(mine).toList()
      ..sort((a, b) => b.time.compareTo(a.time));
    final before = inRange(book.entries, prevRange).where(mine).toList();
    final subs = bySub(entries, widget.categoryId);
    final prevSubs = {
      for (final s in bySub(before, widget.categoryId)) s.key: s.sen,
    };
    // Subcategories only in the period before still show (now RM 0).
    final gone = [
      for (final k in prevSubs.keys)
        if (!subs.any((s) => s.key == k)) Slice(k, 0),
    ];
    final whole = subs.fold(0, (s, x) => s + x.sen);
    final wholeBefore = prevSubs.values.fold(0, (s, x) => s + x);
    final history = categoryHistory(
      book.entries,
      widget.categoryId,
      p,
      _anchor,
    );
    final theme = Theme.of(context);
    final changeStyle = theme.textTheme.bodySmall;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: tr('Previous', 'Sebelum'),
              icon: const Icon(Icons.chevron_left),
              onPressed: () =>
                  setState(() => _anchor = shiftPeriod(p, _anchor, -1)),
            ),
            Text(_label(range), style: theme.textTheme.titleLarge),
            IconButton(
              tooltip: tr('Next', 'Seterusnya'),
              icon: const Icon(Icons.chevron_right),
              onPressed: () =>
                  setState(() => _anchor = shiftPeriod(p, _anchor, 1)),
            ),
          ],
        ),
        statsSection(context, [
          ListTile(
            title: Text(tr('Total', 'Jumlah')),
            subtitle: Text(_change(whole, wholeBefore, prev)),
            trailing: Text(showRm(whole), style: theme.textTheme.titleMedium),
          ),
          // The last 6 periods of this category; the shown one is the last bar.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: SizedBox(
              height: 110,
              child: CustomPaint(
                size: Size.infinite,
                painter: BarsPainter([
                  for (final h in history) (0, h.$2),
                ], gridColor: theme.dividerColor),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                for (final h in history)
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _anchor = h.$1.$1),
                      child: Column(
                        children: [
                          Text(_short(h.$1), style: theme.textTheme.bodySmall),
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
          ),
        ]),
        statsSection(context, [
          if (subs.length > 1)
            SizedBox(
              height: 180,
              child: CustomPaint(
                painter: DonutPainter([for (final s in subs) s.sen]),
                child: Center(child: Text(showRm(whole))),
              ),
            ),
          for (var i = 0; i < subs.length + gone.length; i++)
            () {
              final s = i < subs.length ? subs[i] : gone[i - subs.length];
              final change = _change(s.sen, prevSubs[s.key] ?? 0, prev);
              return ListTile(
                leading: CircleAvatar(
                  radius: 8,
                  backgroundColor: i < subs.length
                      ? sliceColor(i)
                      : theme.disabledColor,
                ),
                title: Text(
                  s.key.isEmpty
                      ? tr('(no subcategory)', '(tiada subkategori)')
                      : s.key,
                ),
                subtitle: Text(
                  [
                    if (whole > 0) '${percent(s.sen, whole)}%',
                    if (change.isNotEmpty) change,
                  ].join(' · '),
                  style: changeStyle,
                ),
                trailing: Text(showRm(s.sen)),
              );
            }(),
        ]),
        if (!AppLook.of(context).sunken) const Divider(),
        statsSection(context, [
          for (final e in entries)
            ListTile(
              dense: true,
              title: Text(
                [
                  if (e.sub.isNotEmpty) e.sub,
                  if (e.note.isNotEmpty) e.note,
                ].join(' · '),
              ),
              subtitle: Text(
                '${e.time.day}/${e.time.month}/${e.time.year} · '
                '${book.accountById(e.accountId)?.name ?? '?'}',
              ),
              trailing: Text(showRm(e.amountSen)),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => EntryEditScreen(entry: e)),
              ),
            ),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: Text(
                  tr(
                    'Nothing here in this period',
                    'Tiada data dalam tempoh ini',
                  ),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ),
        ]),
      ],
    );
  }
}

/// A donut chart: one arc per value, colours from [chartColors].
class DonutPainter extends CustomPainter {
  final List<int> values;
  DonutPainter(this.values);

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold(0, (s, v) => s + v);
    if (total == 0) return;
    final radius = math.min(size.width, size.height) / 2 - 8;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * 0.38;
    var start = -math.pi / 2; // start at 12 o'clock
    for (var i = 0; i < values.length; i++) {
      final sweep = 2 * math.pi * values[i] / total;
      paint.color = sliceColor(i);
      // Small gap between slices, unless the slice is tiny.
      final gap = sweep > 0.04 ? 0.01 : 0.0;
      canvas.drawArc(
        rect.deflate(paint.strokeWidth / 2),
        start + gap,
        sweep - gap,
        false,
        paint,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(DonutPainter old) => old.values != values;
}

/// Pairs of bars (income, expense) per month.
class BarsPainter extends CustomPainter {
  final List<(int, int)> months;
  final Color gridColor;
  BarsPainter(this.months, {required this.gridColor});

  @override
  void paint(Canvas canvas, Size size) {
    final maxV = months.fold(0, (m, x) => math.max(m, math.max(x.$1, x.$2)));
    final grid = Paint()..color = gridColor;
    for (var i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    if (maxV == 0) return;
    final slot = size.width / months.length;
    final barW = slot * 0.28;
    final inc = Paint()..color = incomeColor;
    final exp = Paint()..color = expenseColor;
    for (var i = 0; i < months.length; i++) {
      final x = slot * i + slot / 2;
      final hi = size.height * months[i].$1 / maxV;
      final he = size.height * months[i].$2 / maxV;
      canvas.drawRect(
        Rect.fromLTWH(x - barW - 1, size.height - hi, barW, hi),
        inc,
      );
      canvas.drawRect(Rect.fromLTWH(x + 1, size.height - he, barW, he), exp);
    }
  }

  @override
  bool shouldRepaint(BarsPainter old) => true;
}
