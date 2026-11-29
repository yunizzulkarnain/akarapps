import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';

import '../cloud/cash_cloud.dart';
import '../cloud/google_button.dart';
import '../cloud/cloud_config.dart';
import '../services/cash_book.dart';

/// "Awan & Sync": Google login, notes password, sync status.
class CloudScreen extends StatefulWidget {
  const CloudScreen({super.key});

  @override
  State<CloudScreen> createState() => _CloudScreenState();
}

class _CloudScreenState extends State<CloudScreen> {
  final cloud = CashCloud.instance;
  CashBook? _book;
  bool _busy = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    () async {
      await cloud.load();
      final b = await CashBook.open();
      if (mounted) setState(() => _book = b);
      if (kIsWeb) await cloud.prepareGoogle(); // shows Google's button
    }();
    // Web sign-in finishes in the background: redraw, then sync.
    cloud.loginChanged.addListener(_onLogin);
  }

  @override
  void dispose() {
    cloud.loginChanged.removeListener(_onLogin);
    super.dispose();
  }

  void _onLogin() {
    if (!mounted) return;
    setState(() {});
    if (_book != null) cloud.syncNow(_book!);
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await job();
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Change the notes password. Only offered where the notes key is already
  /// here (so the old password is not needed): a new password, typed twice.
  Future<void> _changePassword() async {
    final a = TextEditingController(), b = TextEditingController();
    final pw = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Change notes password', 'Tukar kata laluan nota')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(
                'Your notes are re-encrypted with the new password and sent '
                    'again. Other devices and the web will then need the new '
                    'password.',
                'Nota anda disulitkan semula dengan kata laluan baru dan '
                    'dihantar semula. Peranti lain dan web akan perlukan kata '
                    'laluan baru.',
              ),
            ),
            TextField(
              controller: a,
              obscureText: true,
              autofocus: true,
              decoration: InputDecoration(
                labelText: tr('New password', 'Kata laluan baru'),
              ),
            ),
            TextField(
              controller: b,
              obscureText: true,
              decoration: InputDecoration(
                labelText: tr('Type it again', 'Taip sekali lagi'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(tr('Cancel', 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, a.text),
            child: Text(tr('Change', 'Tukar')),
          ),
        ],
      ),
    );
    if (pw == null) return;
    if (pw != b.text) {
      setState(
        () => _error = tr(
          'The two passwords differ',
          'Dua kata laluan tidak sama',
        ),
      );
      return;
    }
    await _run(() async {
      final err = await cloud.changeNotesPassword(pw, _book!);
      if (err != null) throw err;
      await cloud.syncNow(_book!);
    });
  }

  Future<void> _askPassword() async {
    final ctrl = TextEditingController();
    final pw = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Notes password', 'Kata laluan nota')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(
                'Notes are encrypted with this password before they go to '
                    'the cloud. Use the same password on other phones and on '
                    'the web. If you lose it, notes in the cloud cannot be read.',
                'Nota disulitkan dengan kata laluan ini sebelum dihantar ke '
                    'awan. Guna kata laluan yang sama di telefon lain dan di web. '
                    'Jika hilang, nota di awan tidak boleh dibaca.',
              ),
            ),
            TextField(
              controller: ctrl,
              obscureText: true,
              autofocus: true,
              decoration: InputDecoration(
                labelText: tr('Password', 'Kata laluan'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(tr('Cancel', 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, ctrl.text),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (pw == null) return;
    await _run(() async {
      final err = await cloud.setNotesPassword(pw);
      if (err != null) {
        throw '$err. ${tr('Forgot it? Change it on your phone: Cloud & Sync > Notes password > Change.', 'Lupa? Tukar di telefon: Awan & Sync > Kata laluan nota > Tukar.')}';
      }
      await cloud.syncNow(_book!);
    });
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Cloud & Sync', 'Awan & Sync'))),
      body: book == null
          ? const Center(child: CircularProgressIndicator())
          : !CloudConfig.ready
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                tr(
                  'Cloud sync is not set up in this version.',
                  'Sync awan belum disediakan dalam versi ini.',
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_busy) const LinearProgressIndicator(),
                ListTile(
                  leading: const Icon(Icons.account_circle),
                  title: Text(
                    cloud.email ?? tr('Not signed in', 'Belum log masuk'),
                  ),
                  trailing: cloud.loggedIn
                      ? TextButton(
                          onPressed: _busy ? null : () => _run(cloud.signOut),
                          child: Text(tr('Sign out', 'Log keluar')),
                        )
                      : kIsWeb
                      ? SizedBox(width: 220, child: googleWebButton())
                      : FilledButton(
                          onPressed: _busy ? null : () => _run(cloud.signIn),
                          child: Text(
                            tr('Sign in with Google', 'Log masuk Google'),
                          ),
                        ),
                ),
                ListTile(
                  leading: const Icon(Icons.lock),
                  title: Text(
                    cloud.hasNotesKey
                        ? tr(
                            'Notes password: set',
                            'Kata laluan nota: sudah ditetapkan',
                          )
                        : tr(
                            'Notes password: not set',
                            'Kata laluan nota: belum',
                          ),
                  ),
                  trailing: cloud.loggedIn
                      ? TextButton(
                          onPressed: _busy
                              ? null
                              : cloud.hasNotesKey
                              ? _changePassword
                              : _askPassword,
                          child: Text(
                            cloud.hasNotesKey
                                ? tr('Change', 'Tukar')
                                : tr('Set', 'Tetapkan'),
                          ),
                        )
                      : null,
                ),
                ListTile(
                  leading: const Icon(Icons.sync),
                  title: ValueListenableBuilder(
                    valueListenable: cloud.status,
                    builder: (_, s, _) => Text(
                      s.isNotEmpty
                          ? s
                          : tr(
                              '${book.pending.length} changes not sent yet',
                              '${book.pending.length} perubahan belum dihantar',
                            ),
                    ),
                  ),
                  trailing: FilledButton.tonal(
                    onPressed: _busy || !cloud.loggedIn || !cloud.hasNotesKey
                        ? null
                        : () => _run(() => cloud.syncNow(book)),
                    child: Text(tr('Sync now', 'Sync sekarang')),
                  ),
                ),
                if (_error.isNotEmpty)
                  Text(
                    _error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
    );
  }
}
