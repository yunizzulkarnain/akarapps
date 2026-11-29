import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../app/lang.dart';

import '../services/cash_book.dart';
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

  Future<void> load() async {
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

  Future<void> signIn() async {
    final google = GoogleSignIn.instance;
    if (!_googleReady) {
      await google.initialize(serverClientId: CloudConfig.googleWebClientId);
      _googleReady = true;
    }
    final account = await google.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw Exception(tr('Google gave no token', 'Google tidak beri token'));
    }
    email = await api.login(idToken, 'Android');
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

  /// Start syncing a few seconds after the last change (so ten quick
  /// edits make one sync, not ten).
  void syncSoon(CashBook book) {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 4), () => syncNow(book));
  }

  /// Watches the book: every local change schedules a sync.
  void attach(CashBook book) {
    book.onLocalChange = () => syncSoon(book);
  }

  Future<void> syncNow(CashBook book) async {
    await load();
    if (!CloudConfig.ready || !loggedIn || _cipher == null || _syncing) return;
    _syncing = true;
    status.value = 'Sync...';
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
        status.value = '${tr('Sync failed', 'Sync gagal')}: ${e.message}';
      }
    } catch (e) {
      status.value = tr(
        'Sync failed (no internet?)',
        'Sync gagal (tiada internet?)',
      );
    } finally {
      _syncing = false;
    }
  }
}
