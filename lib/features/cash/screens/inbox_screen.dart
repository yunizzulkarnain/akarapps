import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart' show pdfrxFlutterInitialize;

import '../../../app/lang.dart';
import '../../../app/look.dart';
import '../../../app/crash_report.dart';
import '../cloud/cash_inbox.dart';
import '../statements/pdf_rows.dart';
import '../statements/screenshot_ocr_stub.dart'
    if (dart.library.io) '../statements/screenshot_ocr.dart';

import 'package:image_picker/image_picker.dart';

import '../statements/statement_parser.dart';
import 'statement_screen.dart';

/// Emails labelled "AkarCash" in Gmail (sent by the Gmail script):
/// bank statements to check, new senders to approve, suspicious ones.
class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  final _inbox = CashInbox.instance;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _inbox.refresh();
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _snack(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _finish(InboxItem i, {bool ignored = false}) async {
    try {
      await _inbox.finish(i, ignored: ignored);
      if (mounted) setState(() {});
    } catch (e) {
      _snack('$e');
    }
  }

  /// Opens an emailed statement (or shows an email without a PDF).
  Future<void> _open(InboxItem item) async {
    if (!item.hasPdf) return _showEmail(item);
    try {
      _snack(tr('Opening statement...', 'Membuka penyata...'));
      final bytes = await _inbox.pdf(item);
      final r = await _check(
        bytes,
        name: item.senderName,
        key: item.domain,
        source: 'email',
      );
      if (r != null) await _finish(item);
    } catch (e) {
      _snack('${tr('Could not open', 'Tidak dapat buka')}: $e');
    }
  }

  /// Upload: a PDF statement, or screenshots of the bank app's history.
  Future<void> _upload() async {
    final pick = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: Text(tr('PDF statement', 'Penyata PDF')),
              onTap: () => Navigator.pop(c, 'pdf'),
            ),
            ListTile(
              leading: const Icon(Icons.screenshot_outlined),
              title: Text(
                tr(
                  'Screenshots of the bank app',
                  'Tangkapan skrin aplikasi bank',
                ),
              ),
              subtitle: Text(
                tr(
                  'Pick one or more, in order. Read on this phone.',
                  'Pilih satu atau lebih, ikut urutan. Dibaca di telefon ini.',
                ),
              ),
              onTap: () => Navigator.pop(c, 'shots'),
            ),
          ],
        ),
      ),
    );
    if (pick == 'pdf') return _uploadPdf();
    if (pick == 'shots') return _uploadShots();
  }

  Future<void> _uploadShots() async {
    final nav = Navigator.of(context);
    try {
      final shots = await ImagePicker().pickMultiImage();
      if (shots.isEmpty) return;
      _snack(tr('Reading screenshots...', 'Membaca tangkapan skrin...'));
      final rows = await screenshotRows([for (final x in shots) x.path]);
      final st = parseScreenshotRows(rows);
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      if (st.lines.isEmpty) {
        await _offerSend(rows);
        return;
      }
      final record = await nav.push<StatementRecord>(
        MaterialPageRoute(
          builder: (_) => StatementScreen(
            from: st.bank.isEmpty
                ? tr('Screenshots', 'Tangkapan skrin')
                : st.bank,
            senderKey: 'shots-${st.bank}',
            source: 'screenshots',
            statement: st,
          ),
        ),
      );
      if (record != null) {
        await _inbox.record(record);
        if (mounted) setState(() {});
      }
    } catch (e) {
      _snack('${tr('Could not read', 'Tidak dapat baca')}: $e');
    }
  }

  /// A PDF from the phone (bank app download, WhatsApp, Drive...).
  Future<void> _uploadPdf() async {
    try {
      // Any type: "pdf only" hides files from WhatsApp/Drive on some phones.
      final picked = await FilePicker.pickFiles(type: FileType.any);
      if (picked.isEmpty) return;
      final bytes = await picked.first.xFile.readAsBytes();
      if (bytes.length < 5 || String.fromCharCodes(bytes.take(4)) != '%PDF') {
        return _snack(tr('That is not a PDF file.', 'Itu bukan fail PDF.'));
      }
      await _check(
        bytes,
        name: tr('Uploaded statement', 'Penyata dimuat naik'),
        key: 'upload',
        source: 'upload',
      );
    } catch (e) {
      _snack('${tr('Could not open', 'Tidak dapat buka')}: $e');
    }
  }

  /// Password (saved one, then any saved one, then ask), read, check,
  /// and add to History. Returns the record when finished.
  Future<StatementRecord?> _check(
    Uint8List bytes, {
    required String name,
    required String key,
    required String source,
  }) async {
    final nav = Navigator.of(context);
    await pdfrxFlutterInitialize();
    final saved = await _inbox.password(key);
    final tries = <String?>[
      saved,
      ...(await _inbox.allPasswords()).where((p) => p != saved),
    ];
    String? pw;
    List<String>? rows;
    var asked = false;
    while (rows == null) {
      pw = tries.isNotEmpty ? tries.removeAt(0) : null;
      try {
        rows = await pdfRows(bytes, password: pw);
      } on PdfNeedsPassword {
        if (tries.isNotEmpty) continue;
        if (!mounted) return null;
        pw = await _askPassword(name, wrong: asked);
        if (pw == null) return null;
        asked = true;
        tries.add(pw);
      }
    }
    if (pw != null) await _inbox.savePassword(key, pw);
    final st = parseStatement(rows);
    if (!mounted) return null;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (st.lines.isEmpty) {
      final read = rows;
      await _offerSend(read);
      return null;
    }
    // An upload remembers its account by bank: "upload-Maybank".
    final senderKey = source == 'upload' ? 'upload-${st.bank}' : key;
    final record = await nav.push<StatementRecord>(
      MaterialPageRoute(
        builder: (_) => StatementScreen(
          from: st.bank.isNotEmpty && source == 'upload' ? st.bank : name,
          senderKey: senderKey,
          source: source,
          statement: st,
        ),
      ),
    );
    if (record != null) {
      await _inbox.record(record);
      if (mounted) setState(() {});
    }
    return record;
  }

  /// Nothing understood: offer to send the text that was read (to our own
  /// crash log) so the reader can be fixed for this layout.
  Future<void> _offerSend(List<String> read) async {
    final send = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Layout not known yet', 'Format belum dikenali')),
        content: Text(
          tr(
            'Read ${read.length} lines but no transactions. Send the text the '
                'app read to your own AkarCash crash log, so the reader can '
                'be fixed for this statement?',
            '${read.length} baris dibaca tetapi tiada transaksi. Hantar teks '
                'yang dibaca ke log ranap AkarCash anda sendiri, supaya '
                'pembaca boleh dibaiki untuk penyata ini?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('No', 'Tidak')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Send', 'Hantar')),
          ),
        ],
      ),
    );
    if (send == true) {
      await CrashReport.record(
        'Statement not read (${read.length} lines)\n${read.take(300).join('\n')}',
        null,
        kind: 'statement',
      );
      await CrashReport.upload();
      if (mounted) _snack(tr('Sent. Thank you!', 'Dihantar. Terima kasih!'));
    }
  }

  Future<String?> _askPassword(String name, {required bool wrong}) {
    final ctl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('PDF password', 'Kata laluan PDF')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              wrong
                  ? tr(
                      'That password did not open it. Try again.',
                      'Kata laluan itu tidak berjaya. Cuba lagi.',
                    )
                  : tr(
                      'For $name. Saved on this phone only.',
                      'Untuk $name. Disimpan di telefon ini sahaja.',
                    ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctl,
              obscureText: true,
              autofocus: true,
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                labelText: tr('Password', 'Kata laluan'),
              ),
              onSubmitted: (v) => Navigator.pop(c, v),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(tr('Cancel', 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, ctl.text),
            child: Text(tr('Open', 'Buka')),
          ),
        ],
      ),
    );
  }

  /// An email without a PDF: read it, then done or ignore.
  Future<void> _showEmail(InboxItem i) async {
    final r = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(i.subject),
        content: SingleChildScrollView(child: Text(i.body)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, 'ignore'),
            child: Text(tr('Ignore', 'Abai')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, 'done'),
            child: Text(tr('Done', 'Selesai')),
          ),
        ],
      ),
    );
    if (r != null) await _finish(i, ignored: r == 'ignore');
  }

  @override
  Widget build(BuildContext context) {
    final items = _inbox.items;
    final ok = items.where((i) => _inbox.isTrusted(i)).toList();
    final ask = items
        .where((i) => !_inbox.isTrusted(i) && i.trust != 'suspicious')
        .toList();
    final bad = items.where((i) => i.trust == 'suspicious').toList();
    final toCheck = _loading
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
              children: [
                if (_error != null) _note(_error!),
                if (items.isEmpty && _error == null)
                  _note(
                    tr(
                      'Nothing to check. Emails labelled "AkarCash" in Gmail '
                          'arrive here within an hour, or upload a PDF.',
                      'Tiada apa untuk disemak. E-mel berlabel "AkarCash" di '
                          'Gmail sampai ke sini dalam sejam, atau muat naik PDF.',
                    ),
                  ),
                if (ok.isNotEmpty) _head(tr('To check', 'Untuk disemak')),
                for (final i in ok) _okTile(i),
                if (ask.isNotEmpty) _head(tr('Needs you', 'Perlu tindakan')),
                for (final i in ask) _askTile(i),
                if (bad.isNotEmpty) _head(tr('Suspicious', 'Mencurigakan')),
                for (final i in bad) _badTile(i),
              ],
            ),
          );
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('Statements', 'Penyata')),
          actions: [
            IconButton(
              tooltip: tr('Refresh', 'Muat semula'),
              icon: const Icon(Icons.refresh),
              onPressed: _load,
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: tr('Inbox', 'Peti masuk')),
              Tab(text: tr('History', 'Sejarah')),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'upload',
          onPressed: _upload,
          icon: const Icon(Icons.upload_file),
          label: Text(tr('Upload PDF', 'Muat naik PDF')),
        ),
        body: TabBarView(children: [toCheck, _historyTab()]),
      ),
    );
  }

  static const _monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// Finished checks, and which of the last 6 months each account has had.
  Widget _historyTab() {
    final h = _inbox.history;
    if (h.isEmpty) {
      return _note(
        tr(
          'Statements you finish checking are listed here.',
          'Penyata yang selesai disemak disenaraikan di sini.',
        ),
      );
    }
    final now = DateTime.now();
    final months = [
      for (var i = 5; i >= 0; i--) DateTime(now.year, now.month - i),
    ];
    final accounts = <String, String>{
      for (final r in h.reversed) r.accountId: r.accountName,
    };
    bool covered(String acc, DateTime m) => h.any(
      (r) =>
          r.accountId == acc &&
          !DateTime(r.from.year, r.from.month).isAfter(m) &&
          !DateTime(r.to.year, r.to.month).isBefore(m),
    );
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
      children: [
        _head(tr('Months checked', 'Bulan disemak')),
        SunkCard(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                for (final a in accounts.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 72,
                          child: Text(a.value, overflow: TextOverflow.ellipsis),
                        ),
                        for (final m in months)
                          Expanded(
                            child: Column(
                              children: [
                                Icon(
                                  covered(a.key, m)
                                      ? Icons.check_circle
                                      : Icons.radio_button_unchecked,
                                  size: 20,
                                  color: covered(a.key, m)
                                      ? Colors.green
                                      : theme.disabledColor,
                                ),
                                Text(
                                  _monthNames[m.month - 1],
                                  style: theme.textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        _head(tr('Checked', 'Disemak')),
        for (final r in h)
          SunkCard(
            child: ListTile(
              leading: Icon(
                r.source == 'upload' ? Icons.upload_file : Icons.mail_outline,
              ),
              title: Text(
                '${r.bank} · ${r.accountName}  '
                '${r.from.day}/${r.from.month} – ${r.to.day}/${r.to.month}/${r.to.year}',
              ),
              subtitle: Text(
                tr(
                  '${r.lines} lines · ${r.added} added · ${r.fixed} fixed · ${r.notes} notes'
                      '${r.balancesOk ? '' : ' · balances did not add up'}\n'
                      'Checked ${r.checked.day}/${r.checked.month}/${r.checked.year}',
                  '${r.lines} baris · ${r.added} ditambah · ${r.fixed} dibetulkan · ${r.notes} nota'
                      '${r.balancesOk ? '' : ' · baki tidak sepadan'}\n'
                      'Disemak ${r.checked.day}/${r.checked.month}/${r.checked.year}',
                ),
              ),
              isThreeLine: true,
            ),
          ),
      ],
    );
  }

  Widget _note(String t) =>
      Padding(padding: const EdgeInsets.all(24), child: Text(t));

  Widget _head(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
    child: Text(t, style: Theme.of(context).textTheme.titleSmall),
  );

  String _when(InboxItem i) => '${i.date.day}/${i.date.month}/${i.date.year}';

  Widget _chip(String t, Color c) => Container(
    margin: const EdgeInsets.only(top: 6, right: 6),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: c.withValues(alpha: .15),
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(t, style: TextStyle(color: c, fontSize: 12)),
  );

  Widget _okTile(InboxItem i) => SunkCard(
    child: ListTile(
      title: Text(i.senderName),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${i.subject}\n${_when(i)}'),
          Wrap(
            children: [
              _chip(switch (i.trust) {
                'bank' => tr('✓ Verified bank', '✓ Bank disahkan'),
                'forwarded' => tr('✓ Forwarded by you', '✓ Dihantar oleh anda'),
                _ => tr('✓ Trusted sender', '✓ Pengirim dipercayai'),
              }, Colors.green),
              if (i.hasPdf) _chip('PDF', Colors.brown),
            ],
          ),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _open(i),
      onLongPress: () => _finish(i, ignored: true),
    ),
  );

  Widget _askTile(InboxItem i) => SunkCard(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('New sender: ${i.senderName}', 'Pengirim baru: ${i.senderName}'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text('${i.domain}\n${i.subject}'),
          _chip(
            i.trust == 'unverified'
                ? tr('Bank name, but not verified', 'Nama bank, tidak disahkan')
                : tr('First time', 'Kali pertama'),
            Colors.orange,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(
                onPressed: () async {
                  try {
                    await _inbox.trust(i);
                    if (mounted) setState(() {});
                  } catch (e) {
                    _snack('$e');
                  }
                },
                child: Text(tr('Trust sender', 'Percaya pengirim')),
              ),
              OutlinedButton(
                onPressed: () => _finish(i, ignored: true),
                child: Text(tr('Ignore', 'Abai')),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _badTile(InboxItem i) => SunkCard(
    child: ListTile(
      leading: const Icon(Icons.gpp_bad_outlined, color: Colors.red),
      title: Text(i.senderName),
      subtitle: Text(
        '${i.domain}\n${tr('Failed Gmail\'s sender check. Not opened.', 'Gagal semakan pengirim Gmail. Tidak dibuka.')}',
      ),
      trailing: TextButton(
        onPressed: () => _finish(i, ignored: true),
        child: Text(tr('Delete', 'Padam')),
      ),
    ),
  );
}
