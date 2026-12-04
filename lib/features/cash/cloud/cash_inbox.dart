import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'cash_cloud.dart';

/// One email from the Gmail script (cloud/akarcash/gmail-inbox).
class InboxItem {
  final String id;
  final DateTime date;
  final String sender;
  final String subject;
  final String trust; // bank, forwarded, new-sender, unverified, suspicious
  final String body;
  final List<({int n, String name, int size})> files;
  InboxItem(
    this.id,
    this.date,
    this.sender,
    this.subject,
    this.trust,
    this.body,
    this.files,
  );

  factory InboxItem.fromJson(Map<String, dynamic> j) => InboxItem(
    j['id'] as String,
    DateTime.fromMillisecondsSinceEpoch(j['date'] as int),
    (j['sender'] as String?) ?? '',
    (j['subject'] as String?) ?? '',
    (j['trust'] as String?) ?? 'new-sender',
    (j['body'] as String?) ?? '',
    [
      for (final f in (j['files'] as List? ?? []))
        (
          n: (f as Map)['n'] as int,
          name: (f['name'] as String?) ?? 'file',
          size: (f['size'] as int?) ?? 0,
        ),
    ],
  );

  /// "noreply@e-statement.cimb.com" -> "e-statement.cimb.com".
  String get domain {
    final m = RegExp(r'@([A-Za-z0-9.-]+)').firstMatch(sender);
    return m == null ? sender.toLowerCase() : m.group(1)!.toLowerCase();
  }

  /// Name shown in lists: "CIMB Islamic" from '"CIMB Islamic" <...>'.
  String get senderName {
    final m = RegExp(r'^"?([^"<]+?)"?\s*<').firstMatch(sender);
    return m == null ? domain : m.group(1)!.trim();
  }

  bool get hasPdf => files.any((f) => f.name.toLowerCase().endsWith('.pdf'));
}

/// The AkarCash Inbox: list, open, approve and finish emails.
class CashInbox {
  CashInbox._();
  static final instance = CashInbox._();
  static const _storage = FlutterSecureStorage();

  /// Emails waiting (for the badge on the home screen).
  final count = ValueNotifier<int>(0);

  List<InboxItem> items = [];
  Set<String> trusted = {}; // sender domains the owner approved

  bool isTrusted(InboxItem i) =>
      i.trust == 'bank' || i.trust == 'forwarded' || trusted.contains(i.domain);

  Future<void> refresh() async {
    final cloud = CashCloud.instance;
    await cloud.load();
    if (!cloud.loggedIn) return;
    final meta = await cloud.api.getMeta();
    trusted = {
      for (final d in (jsonDecode(meta['inbox_trusted'] ?? '[]') as List)) '$d',
    };
    items = [for (final j in await cloud.api.inbox()) InboxItem.fromJson(j)];
    count.value = items.where((i) => i.trust != 'suspicious').length;
  }

  /// Fails quietly (no internet, not signed in): only for the badge.
  Future<void> refreshQuietly() async {
    try {
      await refresh();
    } catch (_) {}
  }

  Future<void> trust(InboxItem item) async {
    trusted.add(item.domain);
    await CashCloud.instance.api.putMeta(
      'inbox_trusted',
      jsonEncode(trusted.toList()..sort()),
    );
  }

  /// Done or ignored: removed from the list, attachments deleted on the server.
  Future<void> finish(InboxItem item, {bool ignored = false}) async {
    await CashCloud.instance.api.setInboxStatus(
      item.id,
      ignored ? 'ignored' : 'done',
    );
    items.remove(item);
    count.value = items.where((i) => i.trust != 'suspicious').length;
  }

  Future<Uint8List> pdf(InboxItem item) {
    final f = item.files.firstWhere(
      (f) => f.name.toLowerCase().endsWith('.pdf'),
    );
    return CashCloud.instance.api.inboxFile(item.id, f.n);
  }

  // PDF passwords and the account each statement belongs to, per sender.
  // Kept on this phone only, in encrypted storage.
  Future<String?> password(String domain) =>
      _storage.read(key: 'inbox_pw:$domain');
  Future<void> savePassword(String domain, String pw) =>
      _storage.write(key: 'inbox_pw:$domain', value: pw);

  Future<String?> accountFor(String domain, String accountNo) =>
      _storage.read(key: 'inbox_acc:$domain|$accountNo');
  Future<void> saveAccountFor(String domain, String accountNo, String id) =>
      _storage.write(key: 'inbox_acc:$domain|$accountNo', value: id);
}
