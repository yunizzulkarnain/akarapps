import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/google_login.dart';
import '../../../app/lang.dart';
import '../../cash/cloud/cloud_api.dart' show CloudError;
import '../models/records.dart';
import '../services/keluarga_store.dart';
import '../services/keluarga_widget_sync.dart';
import 'keluarga_api.dart';

/// Login, the list of trees, and syncing the open tree for AkarKeluarga.
///
/// Anyone with a Google account can sign in. They see the trees they made
/// and the trees they were invited to (by their Gmail address).
class KeluargaCloud {
  KeluargaCloud._();
  static final instance = KeluargaCloud._();

  static const _storage = FlutterSecureStorage();
  static const _kToken = 'akarkeluarga_token';
  static const _kEmail = 'akarkeluarga_email';
  static const _kTree = 'keluarga_open_tree'; // last opened tree id

  final api = KeluargaApi(keluargaWorkerUrl);
  final store = KeluargaStore.instance;
  String? email;
  bool _loaded = false;
  bool _googleReady = false;
  bool _syncing = false;
  bool _again = false;
  Timer? _timer;

  /// Goes up when sign-in state or the tree list changes.
  final changed = ValueNotifier(0);

  /// Text for the UI, e.g. "Synced 10:42" or an error.
  final status = ValueNotifier('');

  List<TreeInfo> trees = [];

  bool get loggedIn => api.token != null;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      api.token = await _storage.read(key: _kToken);
      email = await _storage.read(key: _kEmail);
    } catch (_) {
      // No secure storage (tests): stay logged out.
    }
    store.onLocalChange = syncSoon;
    // Keep the home screen widget up to date after edits and syncs.
    store.changes.addListener(_pushWidget);
    if (loggedIn) await refreshTrees(openLast: true);
    changed.value++;
  }

  Timer? _widgetTimer;
  void _pushWidget() {
    _widgetTimer?.cancel();
    _widgetTimer = Timer(
      const Duration(seconds: 2),
      () => KeluargaWidgetSync.push(store.tree),
    );
  }

  /// Sets up Google sign-in. On the web, Google's own button signs in and
  /// the result arrives here as an event.
  Future<void> prepareGoogle() async {
    if (_googleReady) return;
    _googleReady = true;
    await GoogleLogin.ensure();
    if (kIsWeb) {
      GoogleSignIn.instance.authenticationEvents.listen((event) async {
        if (event is GoogleSignInAuthenticationEventSignIn) {
          try {
            await _finishLogin(event.user);
            status.value = '';
          } catch (e) {
            status.value = '$e';
          }
          changed.value++;
        }
      }, onError: (Object e) => status.value = '$e');
    }
  }

  /// Android: opens Google's sign-in sheet.
  Future<void> signIn() async {
    await prepareGoogle();
    final account = await GoogleSignIn.instance.authenticate();
    await _finishLogin(account);
    changed.value++;
  }

  Future<void> _finishLogin(GoogleSignInAccount account) async {
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw Exception(tr('Google gave no token', 'Google tidak beri token'));
    }
    email = await api.login(idToken, kIsWeb ? 'Web' : 'Android');
    await _storage.write(key: _kToken, value: api.token);
    await _storage.write(key: _kEmail, value: email);
    await refreshTrees(openLast: true);
  }

  Future<void> signOut() async {
    try {
      await api.logout();
    } catch (_) {}
    api.token = null;
    email = null;
    trees = [];
    store.close();
    await _storage.delete(key: _kToken);
    await _storage.delete(key: _kEmail);
    changed.value++;
  }

  /// Reloads the list of trees. With [openLast], opens the tree used last
  /// time (or the only one).
  Future<void> refreshTrees({bool openLast = false}) async {
    try {
      trees = await api.trees();
    } on CloudError catch (e) {
      if (e.notLoggedIn) return signOut();
      status.value = '$e';
    } catch (e) {
      status.value = tr('Offline', 'Tiada sambungan');
    }
    if (openLast && store.treeId == null) {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getString(_kTree);
      final pick =
          trees.where((t) => t.id == last).firstOrNull ??
          (trees.length == 1 ? trees.first : null);
      if (pick != null) await openTree(pick);
    }
    changed.value++;
  }

  Future<void> openTree(TreeInfo t) async {
    await store.open(t.id, t.name, t.role);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTree, t.id);
    changed.value++;
    unawaited(syncNow());
  }

  void closeTree() {
    store.close();
    changed.value++;
  }

  Future<TreeInfo> createTree(String name) async {
    final id = await api.createTree(name);
    await refreshTrees();
    final t = trees.firstWhere((t) => t.id == id);
    await openTree(t);
    return t;
  }

  /// Sync a few seconds after the last change (ten quick edits = one sync).
  void syncSoon() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 3), syncNow);
  }

  /// Pull everything new from the cloud, then push local changes.
  Future<void> syncNow() async {
    final tree = store.treeId;
    if (!loggedIn || tree == null) return;
    if (_syncing) {
      _again = true;
      return;
    }
    _syncing = true;
    status.value = tr('Syncing...', 'Sync...');
    try {
      var more = true;
      while (more) {
        final (items, last, hasMore) = await api.pull(tree, store.syncSeq);
        if (store.treeId != tree) return; // another tree was opened
        store.applyRemote([
          for (final it in items)
            Rec(
              it['kind'] as String,
              (jsonDecode(it['data'] as String) as Map).cast(),
            ),
        ]);
        store.syncSeq = last;
        await store.save();
        more = hasMore;
      }
      final keys = store.pending.toList();
      for (var i = 0; i < keys.length; i += 400) {
        final chunk = keys.sublist(i, (i + 400).clamp(0, keys.length));
        final sent = {for (final k in chunk) k: store.records[k]!.updated};
        await api.push(tree, [
          for (final k in chunk)
            {
              'kind': store.records[k]!.kind,
              'id': store.records[k]!.id,
              'updated': store.records[k]!.updated,
              'deleted': store.records[k]!.deleted,
              'data': jsonEncode(store.records[k]!.data),
            },
        ]);
        // Clear only what did not change again while sending.
        for (final k in chunk) {
          if (store.records[k]?.updated == sent[k]) store.pending.remove(k);
        }
        await store.save();
      }
      final t = DateTime.now();
      status.value =
          '${tr('Synced', 'Sync siap')} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    } on CloudError catch (e) {
      if (e.notLoggedIn) {
        await signOut();
        status.value = tr('Please sign in again', 'Sila log masuk semula');
      } else if (e.status == 403) {
        status.value = tr(
          'You no longer have access to this tree',
          'Anda tiada akses lagi kepada salasilah ini',
        );
      } else {
        status.value = '$e';
      }
    } catch (_) {
      status.value = tr(
        'Offline: changes are kept and sent later',
        'Tiada sambungan: perubahan disimpan dan dihantar kemudian',
      );
    } finally {
      _syncing = false;
      if (_again) {
        _again = false;
        syncSoon();
      }
    }
  }
}
