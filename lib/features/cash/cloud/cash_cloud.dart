import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart'
    show WidgetsBinding, WidgetsBindingObserver, AppLifecycleState;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../app/google_login.dart';
import '../../../app/lang.dart';

import '../services/cash_book.dart';
import '../services/receipts.dart';
import 'cash_sync.dart';
import 'cloud_api.dart';
import 'cloud_config.dart';
import 'note_cipher.dart';

/// Login, notes password and automatic sync for AkarCash.
///
/// Secrets (login token, notes key) are kept in Android's encrypted storage
/// (flutter_secure_storage), never in the normal app files.
class CashCloud {
  CashCloud._();
  static final instance = CashCloud._();

  static const _storage = FlutterSecureStorage();
  static const _kToken = 'akarcash_token';
  static const _kEmail = 'akarcash_email';
  static const _kKey = 'akarcash_notes_key';

  final api = CloudApi(CloudConfig.workerUrl);
  String? email;
  NoteCipher? _cipher;
  bool _loaded = false;
  bool _googleReady = false;
  Timer? _timer;
  bool _syncing = false;

  /// Text for the UI, e.g. "Sync siap 10:42" or an error.
  final status = ValueNotifier<String>('');

  bool get loggedIn => api.token != null;
  bool get hasNotesKey => _cipher != null;

  /// Downloads and decrypts one receipt (used by [Receipts.load]).
  Future<Uint8List> downloadReceipt(String name) async {
    final cipher = _cipher;
    if (cipher == null || !loggedIn) {
      throw StateError('Sign in and set the notes password first');
    }
    return cipher.decryptBytes(await api.getFile(name));
  }

  Future<void> load() async {
    Receipts.download ??= downloadReceipt;
    if (_loaded) return;
    _loaded = true;
    try {
      api.token = await _storage.read(key: _kToken);
      email = await _storage.read(key: _kEmail);
      final key = await _storage.read(key: _kKey);
      if (key != null) _cipher = NoteCipher.fromKeyBytes(base64Decode(key));
    } catch (_) {
      // Secure storage not available (tests): stay logged out.
    }
  }

  /// Goes up when the login state changes (for the web, where sign-in
  /// finishes through Google's button, not a button of ours).
  final loginChanged = ValueNotifier<int>(0);

  /// Sets up Google sign-in once. On the web, sign-ins from Google's button
  /// arrive as events and are finished here.
  Future<void> prepareGoogle() async {
    if (_googleReady) return;
    _googleReady = true;
    final google = GoogleSignIn.instance;
    await GoogleLogin.ensure(); // shared with AkarKeluarga
    if (kIsWeb) {
      google.authenticationEvents.listen((event) async {
        if (event is GoogleSignInAuthenticationEventSignIn) {
          try {
            await _finishLogin(event.user);
            status.value = '';
          } catch (e) {
            status.value = '$e';
          }
          loginChanged.value++;
        }
      }, onError: (Object e) => status.value = '$e');
    }
  }

  /// Android: opens Google's sign-in sheet.
  Future<void> signIn() async {
    await prepareGoogle();
    final account = await GoogleSignIn.instance.authenticate();
    await _finishLogin(account);
  }

  Future<void> _finishLogin(GoogleSignInAccount account) async {
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw Exception(tr('Google gave no token', 'Google tidak beri token'));
    }
    email = await api.login(idToken, kIsWeb ? 'Web' : 'Android');
    await _storage.write(key: _kToken, value: api.token);
    await _storage.write(key: _kEmail, value: email);
  }

  Future<void> signOut() async {
    try {
      await api.logout();
    } catch (_) {}
    api.token = null;
    email = null;
    await _storage.delete(key: _kToken);
    await _storage.delete(key: _kEmail);
    loginChanged.value++;
  }

  /// First time: creates the notes key and saves salt + check in the cloud.
  /// Later (or on a new device): checks the password against the cloud.
  /// Returns an error text, or null when OK.
  Future<String?> setNotesPassword(String password) async {
    if (password.length < 8) {
      return tr('At least 8 characters', 'Sekurang-kurangnya 8 aksara');
    }
    final meta = await api.getMeta();
    final NoteCipher cipher;
    if (meta['notesSalt'] != null && meta['notesCheck'] != null) {
      cipher = await NoteCipher.fromPassword(
        password,
        base64Decode(meta['notesSalt']!),
      );
      if (!await cipher.passesCheck(meta['notesCheck']!)) {
        return tr('Wrong password', 'Kata laluan salah');
      }
    } else {
      final salt = NoteCipher.newSalt();
      cipher = await NoteCipher.fromPassword(password, salt);
      await api.putMeta('notesSalt', base64Encode(salt));
      await api.putMeta('notesCheck', await cipher.makeCheck());
    }
    _cipher = cipher;
    await _storage.write(
      key: _kKey,
      value: base64Encode(await cipher.keyBytes()),
    );
    return null;
  }

  /// New notes password, set from a device that already has the notes key
  /// (the old password is not needed). Makes a new salt and key, saves them
  /// in the cloud, and marks every entry with a note or description to be
  /// sent again, re-encrypted. Returns an error text, or null when OK.
  Future<String?> changeNotesPassword(String password, CashBook book) async {
    if (_cipher == null) {
      return tr('Set the password first', 'Tetapkan kata laluan dulu');
    }
    if (password.length < 8) {
      return tr('At least 8 characters', 'Sekurang-kurangnya 8 aksara');
    }
    final salt = NoteCipher.newSalt();
    final cipher = await NoteCipher.fromPassword(password, salt);
    // Receipts only in the cloud (added elsewhere) are fetched with the old
    // key first, so they can be re-uploaded with the new one.
    for (final name in book.allFiles) {
      try {
        await Receipts.load(name);
      } catch (_) {}
    }
    // Mark first, then switch keys: if the app stops halfway, the next sync
    // still sends everything with whichever key is saved.
    book.markTextForResend();
    for (final name in book.allFiles) {
      book.markFileUpload(name);
    }
    await api.putMeta('notesSalt', base64Encode(salt));
    await api.putMeta('notesCheck', await cipher.makeCheck());
    _cipher = cipher;
    await _storage.write(
      key: _kKey,
      value: base64Encode(await cipher.keyBytes()),
    );
    await book.saveSynced();
    return null;
  }

  /// Start syncing shortly after the last change (so a burst of quick
  /// edits makes one sync, not many).
  void syncSoon(CashBook book, [Duration wait = const Duration(seconds: 1)]) {
    _timer?.cancel();
    _timer = Timer(wait, () => syncNow(book));
  }

  CashBook? _attached;
  int _failures = 0; // in a row, for the retry wait

  /// Turns on automatic sync for [book]. Safe to call more than once.
  /// - every local change: sync about a second later;
  /// - app goes to the background: sync right away (Android allows a few
  ///   seconds), so a quick add from the widget still reaches the cloud;
  /// - app comes back: sync if anything is still waiting;
  /// - no internet: retry after 30 s, 1, 2, then every 5 minutes.
  void attach(CashBook book) {
    book.onLocalChange = () => syncSoon(book);
    if (_attached != null) return;
    _attached = book;
    WidgetsBinding.instance.addObserver(_LifecycleSync(this, book));
  }

  bool _hasWaiting(CashBook book) =>
      book.pending.isNotEmpty ||
      book.pendingUploads.isNotEmpty ||
      book.pendingDeletes.isNotEmpty;

  Future<void> syncNow(CashBook book) async {
    await load();
    if (!CloudConfig.ready || !loggedIn || _cipher == null) return;
    if (_syncing) {
      // A change arrived during a sync: run again once this one ends.
      syncSoon(book, const Duration(seconds: 2));
      return;
    }
    _syncing = true;
    status.value = 'Sync...';
    var failed = false;
    try {
      final (got, sent) = await CashSync(book, api, _cipher!).run();
      final t = DateTime.now();
      status.value =
          '${tr('Synced', 'Sync siap')} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}'
          '${got + sent > 0 ? tr(' (got $got, sent $sent)', ' (terima $got, hantar $sent)') : ''}';
    } on CloudError catch (e) {
      if (e.notLoggedIn) {
        await signOut();
        status.value = tr('Please sign in again', 'Sila log masuk semula');
      } else {
        failed = true;
        status.value = '${tr('Sync failed', 'Sync gagal')}: ${e.message}';
      }
    } catch (e) {
      failed = true;
      status.value = tr(
        'Sync failed (no internet?)',
        'Sync gagal (tiada internet?)',
      );
    } finally {
      _syncing = false;
    }
    // Still something to send (offline, or changed meanwhile): try again.
    if (_hasWaiting(book) && loggedIn) {
      _failures = failed ? _failures + 1 : 0;
      const waits = [30, 60, 120, 300];
      final secs = failed
          ? waits[(_failures - 1).clamp(0, waits.length - 1)]
          : 2;
      syncSoon(book, Duration(seconds: secs));
    } else {
      _failures = 0;
    }
  }
}

/// Syncs when the app is left (paused) or opened again (resumed).
class _LifecycleSync with WidgetsBindingObserver {
  final CashCloud cloud;
  final CashBook book;
  _LifecycleSync(this.cloud, this.book);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.resumed) {
      if (cloud._hasWaiting(book) || state == AppLifecycleState.resumed) {
        cloud.syncNow(book);
      }
    }
  }
}
