import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../logic/cash_summary.dart';
import '../logic/amount_mask.dart';
import '../logic/merchants.dart';
import '../logic/money.dart';
import '../logic/stats.dart';
import '../services/cash_book.dart';
import 'cash_home_screen.dart' show expenseColor, incomeColor;
import 'entry_edit_screen.dart';
import 'pattern_screen.dart';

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

/// Stats: totals per category for a week, month or year (donut + list),
/// and the last 6 months of income vs expense.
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

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('Stats', 'Statistik')),
          bottom: TabBar(
            tabs: [
              Tab(text: tr('Charts', 'Carta')),
              Tab(text: tr('Merchants', 'Kedai')),
            ],
          ),
          actions: [
            DropdownButton<StatsPeriod>(
              value: _period,
              underline: const SizedBox(),
              items: [
                DropdownMenuItem(
                  value: StatsPeriod.week,
                  child: Text(tr('Weekly', 'Mingguan')),
                ),
                DropdownMenuItem(
                  value: StatsPeriod.month,
                  child: Text(tr('Monthly', 'Bulanan')),
                ),
                DropdownMenuItem(
                  value: StatsPeriod.year,
                  child: Text(tr('Yearly', 'Tahunan')),
                ),
              ],
              onChanged: (p) => setState(() => _period = p!),
            ),
            const SizedBox(width: 12),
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
    final list = merchantStats(book.entries, _mMonth);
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
      padding: const EdgeInsets.only(bottom: 24),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(
              tr('Small but often', 'Kecil tapi kerap'),
              style: theme.textTheme.titleSmall,
            ),
          ),
          for (final m in often.take(5)) row(m),
          const Divider(),
        ],
        if (top.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              tr('Where the money goes', 'Ke mana duit pergi'),
              style: theme.textTheme.titleSmall,
            ),
          ),
        for (final m in top) row(m),
      ],
    );
  }

  Widget _body(CashBook book) {
    final range = periodRange(_period, _anchor);
    final entries = inRange(book.entries, range).toList();
    final totals = totalsOf(entries);
    final slices = byCategory(entries, income: _income);
    final whole = _income ? totals.incomeSen : totals.expenseSen;
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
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
          child: SegmentedButton<bool>(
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
        else ...[
          SizedBox(
            height: 220,
            child: CustomPaint(
              painter: DonutPainter([for (final s in slices) s.sen]),
              child: Center(
                child: Text(showRm(whole), style: theme.textTheme.titleMedium),
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < slices.length; i++)
            _sliceTile(book, slices[i], i, whole, range),
        ],
        const Divider(height: 32),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            tr('Last 6 months', '6 bulan terakhir'),
            style: theme.textTheme.titleMedium,
          ),
        ),
        _trend(book, range.$1),
      ],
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
            range: range,
            title: '${c?.name ?? '?'} · ${_label(range)}',
          ),
        ),
      ),
    );
  }

  Widget _trend(CashBook book, DateTime periodStart) {
    final months = monthlyTrend(book.entries, periodStart);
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

/// One category inside a period: subcategory totals, then its entries.
class CategoryStatsScreen extends StatelessWidget {
  final String categoryId;
  final (DateTime, DateTime) range;
  final String title;
  const CategoryStatsScreen({
    super.key,
    required this.categoryId,
    required this.range,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: FutureBuilder(
        future: CashBook.open(),
        builder: (context, snap) {
          final book = snap.data;
          if (book == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListenableBuilder(
            listenable: Listenable.merge([book.changes, AmountMask.hidden]),
            builder: (context, _) => _body(context, book),
          );
        },
      ),
    );
  }

  Widget _body(BuildContext context, CashBook book) {
    final entries =
        inRange(
            book.entries,
            range,
          ).where((e) => e.categoryId == categoryId).toList()
          ..sort((a, b) => b.time.compareTo(a.time));
    final subs = bySub(entries, categoryId);
    final whole = subs.fold(0, (s, x) => s + x.sen);
    final theme = Theme.of(context);
    return ListView(
      children: [
        if (subs.length > 1)
          SizedBox(
            height: 180,
            child: CustomPaint(
              painter: DonutPainter([for (final s in subs) s.sen]),
              child: Center(child: Text(showRm(whole))),
            ),
          ),
        for (var i = 0; i < subs.length; i++)
          ListTile(
            leading: CircleAvatar(radius: 8, backgroundColor: sliceColor(i)),
            title: Text(
              subs[i].key.isEmpty
                  ? tr('(no subcategory)', '(tiada subkategori)')
                  : subs[i].key,
            ),
            subtitle: Text('${percent(subs[i].sen, whole)}%'),
            trailing: Text(showRm(subs[i].sen)),
          ),
        const Divider(),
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
                tr('Nothing here yet', 'Tiada data'),
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ),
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
