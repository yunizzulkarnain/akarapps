import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Talks to the AkarCash Worker (cloud/akarcash/worker.js).
class CloudApi {
  final String baseUrl;
  final http.Client _http;
  String? token; // this device's login token from /auth/google

  CloudApi(this.baseUrl, {http.Client? client, this.token})
    : _http = client ?? http.Client();

  Map<String, String> get _headers => {
    'content-type': 'application/json',
    if (token != null) 'authorization': 'Bearer $token',
  };

  Future<Map<String, dynamic>> _send(
    String method,
    String path, [
    Object? body,
  ]) async {
    final req = http.Request(method, Uri.parse('$baseUrl$path'))
      ..headers.addAll(_headers);
    if (body != null) req.body = jsonEncode(body);
    final res = await http.Response.fromStream(
      await _http.send(req).timeout(const Duration(seconds: 30)),
    );
    final data = res.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw CloudError(res.statusCode, '${data['error'] ?? res.body}');
    }
    return data;
  }

  /// Google sign-in token -> this device's own token. Returns the email.
  Future<String> login(String googleIdToken, String device) async {
    final r = await _send('POST', '/auth/google', {
      'idToken': googleIdToken,
      'device': device,
    });
    token = r['token'] as String;
    return r['email'] as String;
  }

  Future<void> logout() => _send('POST', '/auth/logout');

  /// Crash reports (lib/app/crash_report.dart).
  Future<void> sendCrashes(List<Map<String, dynamic>> reports) =>
      _send('POST', '/crash', {'reports': reports});

  Future<void> push(List<Map<String, dynamic>> items) =>
      _send('POST', '/sync/push', {'items': items});

  /// Changes after [since]: (items, last seq, more pages waiting).
  Future<(List<Map<String, dynamic>>, int, bool)> pull(int since) async {
    final r = await _send('GET', '/sync/pull?since=$since');
    return (
      (r['items'] as List).cast<Map<String, dynamic>>(),
      r['last'] as int,
      r['more'] as bool,
    );
  }

  // ---- Receipt files (already encrypted by the caller) ----

  Uri _file(String name) =>
      Uri.parse('$baseUrl/files/${Uri.encodeComponent(name)}');

  Map<String, String> get _auth => {
    if (token != null) 'authorization': 'Bearer $token',
  };

  Future<void> putFile(String name, List<int> bytes) async {
    final res = await _http
        .put(
          _file(name),
          headers: {..._auth, 'content-type': 'application/octet-stream'},
          body: bytes,
        )
        .timeout(const Duration(minutes: 2));
    if (res.statusCode != 200) throw CloudError(res.statusCode, res.body);
  }

  Future<Uint8List> getFile(String name) async {
    final res = await _http
        .get(_file(name), headers: _auth)
        .timeout(const Duration(minutes: 2));
    if (res.statusCode != 200) throw CloudError(res.statusCode, res.body);
    return res.bodyBytes;
  }

  Future<void> deleteFile(String name) async {
    final res = await _http.delete(_file(name), headers: _auth);
    if (res.statusCode != 200 && res.statusCode != 404) {
      throw CloudError(res.statusCode, res.body);
    }
  }

  // ---- Inbox: emails from the Gmail script (bank statements) ----

  Future<List<Map<String, dynamic>>> inbox({String status = 'new'}) async =>
      ((await _send('GET', '/inbox?status=$status'))['items'] as List)
          .cast<Map<String, dynamic>>();

  Future<Uint8List> inboxFile(String id, int n) async {
    final res = await _http
        .get(Uri.parse('$baseUrl/inbox/$id/file/$n'), headers: _auth)
        .timeout(const Duration(minutes: 2));
    if (res.statusCode != 200) throw CloudError(res.statusCode, res.body);
    return res.bodyBytes;
  }

  /// done / ignored also deletes the attachments on the server.
  Future<void> setInboxStatus(String id, String status) =>
      _send('POST', '/inbox/$id/status', {'status': status});

  /// Chat about a spending pattern (Workers AI). Returns the reply and how
  /// many chats are left today.
  Future<(String, int)> aiChat(
    String context,
    List<Map<String, String>> messages,
  ) async {
    final r = await _send('POST', '/ai/chat', {
      'context': context,
      'messages': messages,
    });
    return (r['reply'] as String, (r['left'] as num).toInt());
  }

  Future<Map<String, String>> getMeta() async =>
      (await _send('GET', '/meta')).cast<String, String>();

  Future<void> putMeta(String key, String value) =>
      _send('PUT', '/meta', {'key': key, 'value': value});
}

class CloudError implements Exception {
  final int status;
  final String message;
  CloudError(this.status, this.message);
  bool get notLoggedIn => status == 401;
  @override
  String toString() => 'Cloud $status: $message';
}
