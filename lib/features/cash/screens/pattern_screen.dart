import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../logic/amount_mask.dart';
import '../logic/money.dart';
import '../logic/pattern.dart';
import '../models/cash_models.dart';
import '../services/cash_book.dart';
import 'ai_chat_screen.dart';
import 'cash_home_screen.dart' show expenseColor;
import 'entry_edit_screen.dart';

/// One habit up close: every similar transaction on a 12-month timeline,
/// which weekdays / days of the month / times of day, plain-language
/// findings, the full list with dates, and a chat to talk it over.
class PatternScreen extends StatefulWidget {
  final String title;
  final List<CashEntry> entries;
  const PatternScreen({super.key, required this.title, required this.entries});

  @override
  State<PatternScreen> createState() => _PatternScreenState();
}

class _PatternScreenState extends State<PatternScreen> {
  late DateTime _end = _defaultEnd();

  DateTime _defaultEnd() {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  static List<String> get _wd => [
    tr('Mon', 'Isn'), tr('Tue', 'Sel'), tr('Wed', 'Rab'), tr('Thu', 'Kha'), //
    tr('Fri', 'Jum'), tr('Sat', 'Sab'), tr('Sun', 'Aha'),
  ];

  List<String> _findings(Pattern p) {
    final out = <String>[];
    final every = p.everyDays;
    if (every != null) {
      out.add(
        every <= 1
            ? tr('Almost every day.', 'Hampir setiap hari.')
            : tr(
                'About every ${every.toStringAsFixed(0)} days.',
                'Lebih kurang setiap ${every.toStringAsFixed(0)} hari.',
              ),
      );
    }
    final w = p.byWeekday;
    final top = w.indexOf(w.reduce(math.max));
    if (p.count >= 5 && w[top] / p.count >= 0.3) {
      out.add(
        tr(
          'Most often on ${_wd[top]} (${(w[top] * 100 / p.count).round()}%).',
          'Paling kerap pada hari ${_wd[top]} (${(w[top] * 100 / p.count).round()}%).',
        ),
      );
    }
    if (p.count >= 5 && p.weekendShare >= 0.6) {
      out.add(
        tr(
          '${(p.weekendShare * 100).round()}% on Fri–Sun.',
          '${(p.weekendShare * 100).round()}% pada Jum–Aha.',
        ),
      );
    }
    if (p.count >= 5 && p.paydayShare >= 0.45) {
      out.add(
        tr(
          '${(p.paydayShare * 100).round()}% around payday (25th to 3rd).',
          '${(p.paydayShare * 100).round()}% sekitar hari gaji (25 hingga 3hb).',
        ),
      );
    }
    final t = p.byTimeOfDay;
    if (t != null) {
      final names = [
        tr('morning', 'pagi'), tr('midday', 'tengah hari'), //
        tr('afternoon', 'petang'),
        tr('evening', 'malam'),
        tr('late night', 'lewat malam'),
      ];
      final i = t.indexOf(t.reduce(math.max));
      final share = t[i] / t.reduce((a, b) => a + b);
      if (share >= 0.5) {
        out.add(
          tr(
            'Mostly in the ${names[i]} (${(share * 100).round()}%).',
            'Kebanyakannya waktu ${names[i]} (${(share * 100).round()}%).',
          ),
        );
      }
    }
    final tr3 = p.trend(DateTime.now());
    if (tr3 != null && tr3.abs() >= 0.15) {
      final pct = (tr3.abs() * 100).round();
      out.add(
        tr3 > 0
            ? tr(
                'Up $pct% in the last 3 months.',
                'Naik $pct% dalam 3 bulan lepas.',
              )
            : tr(
                'Down $pct% in the last 3 months.',
                'Turun $pct% dalam 3 bulan lepas.',
              ),
      );
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: AmountMask.hidden,
      builder: (context, _, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final p = Pattern(widget.entries);
    final theme = Theme.of(context);
    final months = p.monthly(_end);
    final start = DateTime(_end.year, _end.month - 11);
    final findings = _findings(p);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      floatingActionButton: p.count < 2
          ? null
          : FloatingActionButton.extended(
              heroTag: 'ai',
              icon: const Icon(Icons.forum_outlined),
              label: Text(tr('Talk about it', 'Bincang')),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AiChatScreen(
                    title: widget.title,
                    context: p.summaryForAi(widget.title, DateTime.now()),
                  ),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _fact(tr('Times', 'Kali'), '${p.count}'),
                _fact(tr('Total', 'Jumlah'), showRm(p.totalSen)),
                _fact(tr('Average', 'Purata'), showRm(p.averageSen)),
                if (p.first != null)
                  _fact(
                    tr('Since', 'Sejak'),
                    '${p.first!.day}/${p.first!.month}/${p.first!.year}',
                  ),
              ],
            ),
          ),
          if (findings.isNotEmpty)
            Card(
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final f in findings)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text('• $f'),
                      ),
                  ],
                ),
              ),
            ),
          _section(
            tr('Timeline', 'Garis masa'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => setState(
                    () => _end = DateTime(_end.year, _end.month - 12),
                  ),
                ),
                Text(
                  '${start.year == _end.year ? '' : '${start.year}–'}${_end.year}',
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => setState(
                    () => _end = DateTime(_end.year, _end.month + 12),
                  ),
                ),
              ],
            ),
          ),
          _bars(
            [for (final m in months) m.toDouble()],
            [
              for (var i = 0; i < 12; i++)
                monthLabel(DateTime(start.year, start.month + i))
                    .substring(0, 3),
            ],
            height: 140,
          ),
          _section(tr('Day of the week', 'Hari dalam minggu')),
          _bars([for (final n in p.byWeekday) n.toDouble()], _wd, height: 90),
          _section(tr('Day of the month', 'Hari dalam bulan')),
          _bars(
            [for (final n in p.byDayOfMonth) n.toDouble()],
            [for (var d = 1; d <= 31; d++) d % 5 == 1 ? '$d' : ''],
            height: 80,
          ),
          if (p.byTimeOfDay case final t?) ...[
            _section(tr('Time of day', 'Waktu')),
            _bars(
              [for (final n in t) n.toDouble()],
              [
                tr('Morning', 'Pagi'), tr('Midday', 'T.hari'), //
                tr('Afternoon', 'Petang'),
                tr('Evening', 'Malam'),
                tr('Late', 'Lewat'),
              ],
              height: 90,
            ),
          ],
          _section(tr('All of them', 'Semua')),
          for (final e in p.entries.take(300)) _row(context, e, theme),
          if (p.count > 300)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                tr('Showing the latest 300.', 'Menunjukkan 300 terkini.'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _fact(String label, String value) =>
      Chip(label: Text('$label: $value'), visualDensity: VisualDensity.compact);

  Widget _section(String t, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 8, 4),
    child: Row(
      children: [
        Expanded(child: Text(t, style: Theme.of(context).textTheme.titleSmall)),
        ?trailing,
      ],
    ),
  );

  /// Simple bar chart: one bar per value, labels under them.
  Widget _bars(
    List<double> values,
    List<String> labels, {
    double height = 100,
  }) {
    final theme = Theme.of(context);
    final max = values.isEmpty ? 0.0 : values.reduce(math.max);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SizedBox(
        height: height + 18,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < values.length; i++)
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      height: max == 0
                          ? 0
                          : math.max(2, values[i] / max * height),
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      decoration: BoxDecoration(
                        color: values[i] == 0
                            ? theme.colorScheme.surfaceContainerHighest
                            : expenseColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    SizedBox(
                      height: 18,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          i < labels.length ? labels[i] : '',
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, CashEntry e, ThemeData theme) {
    final t = e.time;
    final time =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    return ListTile(
      dense: true,
      title: Text(e.note.isEmpty ? (e.sub.isEmpty ? '-' : e.sub) : e.note),
      subtitle: Text(
        '${_wd[t.weekday - 1]} ${t.day}/${t.month}/${t.year} · $time',
      ),
      trailing: Text(showRm(e.amountSen)),
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => EntryEditScreen(entry: e)),
        );
        // The entry may have changed: rebuild from the book.
        final book = await CashBook.open();
        if (!mounted) return;
        final ids = {for (final x in widget.entries) x.id};
        widget.entries
          ..clear()
          ..addAll(book.entries.where((x) => ids.contains(x.id)));
        setState(() {});
      },
    );
  }
}
