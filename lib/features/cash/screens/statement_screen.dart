import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import 'cash_home_screen.dart' show expenseColor, incomeColor;
import '../../../app/look.dart';
import '../cloud/cash_inbox.dart';
import '../logic/amount_mask.dart';
import '../models/cash_models.dart';
import '../services/cash_book.dart';
import '../statements/reconcile.dart';
import '../statements/statement_parser.dart';
import 'entry_edit_screen.dart';

/// One bank statement checked against AkarCash:
/// missing lines (add them), amounts that differ, matched lines (merchant
/// name into the note), and entries the bank does not have.
/// Returns a [StatementRecord] when the user finishes (for History; an
/// email is then marked done), or null when they leave without finishing.
class StatementScreen extends StatefulWidget {
  final String from; // shown name: "CIMB Islamic", "Maybank"
  final String
  senderKey; // remembers the account: email domain or upload-<bank>
  final String source; // email / upload
  final Statement statement;
  const StatementScreen({
    super.key,
    required this.from,
    required this.senderKey,
    required this.source,
    required this.statement,
  });

  @override
  State<StatementScreen> createState() => _StatementScreenState();
}

class _StatementScreenState extends State<StatementScreen> {
  CashBook? _book;
  String? _accountId;
  LineState _tab = LineState.missing;
  final _handled = <String>{}; // statement lines added, skipped or kept
  final _merchant = <String, bool>{}; // matched line -> add merchant to note
  int _added = 0, _fixed = 0, _notes = 0; // for History

  Statement get _st => widget.statement;

  @override
  void initState() {
    super.initState();
    CashBook.open().then((book) async {
      var id = await CashInbox.instance.accountFor(
        widget.senderKey,
        _st.accountNo,
      );
      if (book.accountById(id) == null) id = _guessAccount(book);
      if (mounted) {
        setState(() {
          _book = book;
          _accountId = id;
        });
      }
    });
  }

  /// "maybank" sender -> an account named MBB / Maybank, and so on.
  String? _guessAccount(CashBook book) {
    final d = '${widget.senderKey} ${_st.bank}'.toLowerCase();
    final names = d.contains('maybank')
        ? ['mbb', 'maybank', 'mae']
        : d.contains('cimb')
        ? ['cimb']
        : d.contains('bsn')
        ? ['bsn']
        : <String>[];
    for (final a in book.accounts) {
      if (names.any(a.name.toLowerCase().contains)) return a.id;
    }
    return null;
  }

  Future<void> _setAccount(String id) async {
    setState(() => _accountId = id);
    await CashInbox.instance.saveAccountFor(
      widget.senderKey,
      _st.accountNo,
      id,
    );
  }

  void _snack(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  String _date(DateTime d) => '${d.day}/${d.month}';

  Future<void> _add(StatementLine l) async {
    final book = _book!;
    final guess = guessCategory(l.merchant, book.entries);
    final draft = CashEntry(
      type: l.isSavingsGoal
          ? EntryType.transfer
          : l.amountSen > 0
          ? EntryType.income
          : EntryType.expense,
      amountSen: l.amountSen.abs(),
      accountId: _accountId!,
      categoryId: l.isSavingsGoal ? null : guess?.$1,
      sub: l.isSavingsGoal ? '' : (guess?.$2 ?? ''),
      note: l.merchant,
      description: l.desc,
      time: DateTime(l.date.year, l.date.month, l.date.day, 12),
    );
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EntryEditScreen(draft: draft)),
    );
    if (saved == true && mounted) {
      setState(() {
        _handled.add(l.key);
        _added++;
      });
    }
  }

  Future<void> _useBankAmount(LineMatch m) async {
    await _book!.putEntry(m.entry!.edited(amountSen: m.line.amountSen.abs()));
    if (mounted) {
      setState(() {
        _handled.add(m.line.key);
        _fixed++;
      });
    }
  }

  Future<void> _saveNotes(Iterable<LineMatch> matched) async {
    var n = 0;
    for (final m in matched) {
      if (!(_merchant[m.line.key] ?? _wantsMerchant(m))) continue;
      final note = noteWithMerchant(m.entry!.note, m.line.merchant);
      if (note == m.entry!.note) continue;
      await _book!.putEntry(m.entry!.edited(note: note));
      n++;
    }
    _notes += n;
    if (!mounted) return;
    setState(() {});
    _snack(tr('$n notes updated', '$n nota dikemas kini'));
  }

  /// On by default when the note does not name the merchant yet.
  bool _wantsMerchant(LineMatch m) =>
      noteWithMerchant(m.entry!.note, m.line.merchant) != m.entry!.note;

  Future<void> _finish(int left) async {
    if (left > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          content: Text(
            tr(
              '$left lines still to check. Finish anyway?',
              '$left baris belum disemak. Selesai juga?',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(tr('Back', 'Kembali')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(tr('Finish', 'Selesai')),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    if (!mounted) return;
    final acc = _book!.accountById(_accountId);
    Navigator.pop(
      context,
      StatementRecord(
        checked: DateTime.now(),
        from: _st.from!,
        to: _st.to!,
        bank: _st.bank.isEmpty ? widget.from : _st.bank,
        accountId: acc?.id ?? '',
        accountName: acc?.name ?? '',
        lines: _st.lines.length,
        added: _added,
        fixed: _fixed,
        notes: _notes,
        balancesOk: _st.balancesAddUp,
        source: widget.source,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    final title =
        '${widget.from} · '
        '${_st.to == null ? '' : '${_st.to!.month}/${_st.to!.year}'}';
    if (book == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final accountPicker = Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: DropdownButtonFormField<String>(
        initialValue: _accountId,
        decoration: InputDecoration(
          labelText: tr('This statement is for', 'Penyata ini untuk akaun'),
          border: const OutlineInputBorder(),
          helperText: _st.accountNo.isEmpty ? null : _st.accountNo,
        ),
        items: [
          for (final a in book.accounts)
            DropdownMenuItem(value: a.id, child: Text(a.name)),
        ],
        onChanged: (v) => v == null ? null : _setAccount(v),
      ),
    );
    final acc = _accountId;
    if (acc == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Column(children: [accountPicker]),
      );
    }
    return ListenableBuilder(
      listenable: Listenable.merge([book.changes, AmountMask.hidden]),
      builder: (context, _) {
        final r = reconcile(_st, book.entries, acc);
        final missing = r.of(LineState.missing).toList();
        final differs = r.of(LineState.differs).toList();
        final matched = r.of(LineState.matched).toList();
        final left = [
          ...missing,
          ...differs,
        ].where((m) => !_handled.contains(m.line.key)).length;
        final theme = Theme.of(context);
        return Scaffold(
          appBar: AppBar(
            title: Text(title),
            actions: [
              TextButton(
                onPressed: () => _finish(left),
                child: Text(tr('Finish', 'Selesai')),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              accountPicker,
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: Text(
                  _st.lines.every((l) => l.balanceSen == null)
                      ? tr(
                          '${_st.lines.length} lines read (no balances on screenshots: check Missing and the list at the bottom).',
                          '${_st.lines.length} baris dibaca (tiada baki pada tangkapan skrin: semak Tiada dan senarai di bawah).',
                        )
                      : _st.balancesAddUp
                      ? tr(
                          '✓ All ${_st.lines.length} lines read; balances add up.',
                          '✓ Semua ${_st.lines.length} baris dibaca; baki sepadan.',
                        )
                      : tr(
                          '⚠ Balances do not add up: some lines may be misread.',
                          '⚠ Baki tidak sepadan: ada baris mungkin salah baca.',
                        ),
                  style: TextStyle(
                    color: _st.balancesAddUp ? Colors.green : Colors.orange,
                  ),
                ),
              ),
              _gapCard(balanceGap(_st, book.entries, book.accountById(acc)!)),
              Padding(
                padding: const EdgeInsets.all(12),
                child: PillTabs<LineState>(
                  segments: [
                    ButtonSegment(
                      value: LineState.missing,
                      label: Text(
                        '${tr('Missing', 'Tiada')} ${missing.where((m) => !_handled.contains(m.line.key)).length}',
                      ),
                    ),
                    ButtonSegment(
                      value: LineState.differs,
                      label: Text(
                        '${tr('Differs', 'Beza')} ${differs.where((m) => !_handled.contains(m.line.key)).length}',
                      ),
                    ),
                    ButtonSegment(
                      value: LineState.matched,
                      label: Text(
                        '${tr('Matched', 'Sepadan')} ${matched.length}',
                      ),
                    ),
                  ],
                  selected: {_tab},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => _tab = s.first),
                ),
              ),
              if (_tab == LineState.missing) ...[
                if (missing.isEmpty) _empty(),
                for (final m in missing) _missingTile(m),
              ],
              if (_tab == LineState.differs) ...[
                if (differs.isEmpty) _empty(),
                for (final m in differs) _differsTile(book, m),
              ],
              if (_tab == LineState.matched) ...[
                if (matched.isEmpty) _empty(),
                for (final m in matched) _matchedTile(book, m),
                if (matched.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: FilledButton(
                      onPressed: () => _saveNotes(matched),
                      child: Text(tr('Save notes', 'Simpan nota')),
                    ),
                  ),
              ],
              if (r.extra.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text(
                    tr(
                      'In AkarCash, not in this statement',
                      'Ada dalam AkarCash, tiada dalam penyata',
                    ),
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    tr(
                      'Maybe another account (Cash?) or another date.',
                      'Mungkin akaun lain (Tunai?) atau tarikh lain.',
                    ),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                for (final e in r.extra)
                  ListTile(
                    dense: true,
                    title: Text(
                      e.note.isEmpty
                          ? (book.categoryById(e.categoryId)?.name ?? '')
                          : e.note,
                    ),
                    subtitle: Text(_date(e.time)),
                    trailing: Text(showRm(signedOn(e, acc))),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => EntryEditScreen(entry: e),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }

  /// Bank balance vs AkarCash at the statement's start and end, and how
  /// much of the gap this month added.
  Widget _gapCard(BalanceGap g) {
    final end = g.endGap;
    if (end == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final ok = end == 0;
    String rm(int sen) => showRm(sen);
    Widget row(String label, String value, {TextStyle? style}) => Row(
      children: [
        Expanded(child: Text(label)),
        Text(value, style: style),
      ],
    );
    return SunkCard(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'Balance on ${_st.to!.day}/${_st.to!.month}',
                'Baki pada ${_st.to!.day}/${_st.to!.month}',
              ),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            row(tr('Bank', 'Bank'), rm(g.bankEnd!)),
            row('AkarCash', rm(g.mineEnd)),
            row(
              ok ? tr('No gap', 'Tiada beza') : tr('Gap', 'Beza'),
              ok ? '✓' : '${end > 0 ? '+' : '−'}${rm(end.abs())}',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: ok ? Colors.green : Colors.orange,
              ),
            ),
            if (!ok) ...[
              const SizedBox(height: 6),
              Text(switch ((g.startGap, g.thisMonth)) {
                (final int s0, final int m) when s0 != 0 && m == 0 => tr(
                  'The same gap was there at the start: it comes from an earlier month (check that statement) or a wrong opening balance.',
                  'Beza yang sama sudah ada di awal: ia dari bulan sebelum (semak penyata itu) atau baki permulaan salah.',
                ),
                (final int s0, final int m) when s0 != 0 => tr(
                  '${rm(s0.abs())} of it was there at the start (an earlier month); this month adds ${m > 0 ? '+' : '−'}${rm(m.abs())}: see Missing below.',
                  '${rm(s0.abs())} sudah ada di awal (bulan sebelum); bulan ini tambah ${m > 0 ? '+' : '−'}${rm(m.abs())}: lihat Tiada di bawah.',
                ),
                _ =>
                  end > 0
                      ? tr(
                          'Bank has more: money in not recorded, or spending recorded on this account that was paid another way. See Missing and the list at the bottom.',
                          'Bank lebih: duit masuk tidak direkod, atau belanja direkod pada akaun ini tetapi dibayar cara lain. Lihat Tiada dan senarai di bawah.',
                        )
                      : tr(
                          'AkarCash has more: spending not recorded, or income recorded on the wrong account. See Missing.',
                          'AkarCash lebih: belanja tidak direkod, atau pendapatan pada akaun salah. Lihat Tiada.',
                        ),
              }, style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }

  Widget _empty() => Padding(
    padding: const EdgeInsets.all(32),
    child: Center(child: Text(tr('Nothing here', 'Tiada'))),
  );

  Widget _amount(int sen) => Text(
    showRm(sen),
    style: TextStyle(
      fontWeight: FontWeight.w600,
      color: sen > 0 ? incomeColor : expenseColor,
    ),
  );

  Widget _missingTile(LineMatch m) {
    final l = m.line;
    final done = _handled.contains(l.key);
    return Opacity(
      opacity: done ? .5 : 1,
      child: SunkCard(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l.merchant,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  _amount(l.amountSen),
                ],
              ),
              Text('${_date(l.date)} · ${l.desc}'),
              if (l.isSavingsGoal)
                Text(
                  tr(
                    'Savings goal: a transfer to a Tabung account.',
                    'Matlamat simpanan: pindahan ke akaun Tabung.',
                  ),
                  style: const TextStyle(color: Colors.green),
                ),
              if (!done)
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      onPressed: () => _add(l),
                      child: Text(tr('Add', 'Tambah')),
                    ),
                    OutlinedButton(
                      onPressed: () => setState(() => _handled.add(l.key)),
                      child: Text(tr('Skip', 'Langkau')),
                    ),
                  ],
                )
              else
                Text(tr('✓ Done', '✓ Selesai')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _differsTile(CashBook book, LineMatch m) {
    final l = m.line, e = m.entry!;
    final done = _handled.contains(l.key);
    final cat = book.categoryById(e.categoryId)?.name ?? '';
    return Opacity(
      opacity: done ? .5 : 1,
      child: SunkCard(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.merchant, style: Theme.of(context).textTheme.titleMedium),
              Text(
                '${_date(l.date)} · $cat${e.note.isEmpty ? '' : ' · ${e.note}'}',
              ),
              Row(
                children: [
                  Expanded(child: Text(tr('Bank', 'Bank'))),
                  _amount(l.amountSen),
                ],
              ),
              Row(
                children: [
                  Expanded(child: Text('AkarCash')),
                  _amount(signedOn(e, _accountId!)),
                ],
              ),
              if (!done)
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      onPressed: () => _useBankAmount(m),
                      child: Text(tr('Use bank amount', 'Guna jumlah bank')),
                    ),
                    OutlinedButton(
                      onPressed: () => setState(() => _handled.add(l.key)),
                      child: Text(tr('Keep mine', 'Kekalkan')),
                    ),
                  ],
                )
              else
                Text(tr('✓ Done', '✓ Selesai')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _matchedTile(CashBook book, LineMatch m) {
    final e = m.entry!;
    final on = _merchant[m.line.key] ?? _wantsMerchant(m);
    final cat = book.categoryById(e.categoryId);
    final shown = on ? noteWithMerchant(e.note, m.line.merchant) : e.note;
    return SunkCard(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        children: [
          ListTile(
            dense: true,
            title: Text(
              cat == null
                  ? tr('Transfer', 'Pindah')
                  : '${cat.emoji} ${cat.name}${e.sub.isEmpty ? '' : ' · ${e.sub}'}',
            ),
            subtitle: Text(
              '${_date(e.time)} · ${shown.isEmpty ? tr('(no note)', '(tiada nota)') : shown}',
            ),
            trailing: _amount(m.line.amountSen),
          ),
          if (_wantsMerchant(m))
            CheckboxListTile(
              dense: true,
              value: on,
              title: Text(
                tr(
                  'Add "${m.line.merchant}" to note',
                  'Tambah "${m.line.merchant}" ke nota',
                ),
              ),
              onChanged: (v) =>
                  setState(() => _merchant[m.line.key] = v ?? false),
            ),
        ],
      ),
    );
  }
}
