import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../cash/cloud/cloud_api.dart' show CloudError;

/// The AkarKeluarga Worker (cloud/akarkeluarga/worker.js).
const keluargaWorkerUrl = 'https://akarkeluarga-api.xntr.workers.dev';

/// One family tree this account can open.
typedef TreeInfo = ({String id, String name, String role, String owner});

/// Talks to the AkarKeluarga Worker. Errors are [CloudError]s.
class KeluargaApi {
  final String baseUrl;
  final http.Client _http;
  String? token; // this device's login token from /auth/google

  KeluargaApi(this.baseUrl, {http.Client? client, this.token})
    : _http = client ?? http.Client();

  Future<Map<String, dynamic>> _send(
    String method,
    String path, [
    Object? body,
  ]) async {
    final req = http.Request(method, Uri.parse('$baseUrl$path'))
      ..headers['content-type'] = 'application/json';
    if (token != null) req.headers['authorization'] = 'Bearer $token';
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

  Future<List<TreeInfo>> trees() async {
    final r = await _send('GET', '/trees');
    return [
      for (final t in (r['trees'] as List).cast<Map<String, dynamic>>())
        (
          id: t['id'] as String,
          name: t['name'] as String,
          role: t['role'] as String,
          owner: t['owner'] as String,
        ),
    ];
  }

  Future<String> createTree(String name) async =>
      (await _send('POST', '/trees', {'name': name}))['id'] as String;

  Future<void> renameTree(String tree, String name) =>
      _send('PUT', '/trees/$tree', {'name': name});

  Future<List<({String email, String role})>> members(String tree) async {
    final r = await _send('GET', '/trees/$tree/members');
    return [
      for (final m in (r['members'] as List).cast<Map<String, dynamic>>())
        (email: m['email'] as String, role: m['role'] as String),
    ];
  }

  Future<void> invite(String tree, String email) =>
      _send('POST', '/trees/$tree/members', {'email': email});

  Future<void> removeMember(String tree, String email) =>
      _send('DELETE', '/trees/$tree/members/${Uri.encodeComponent(email)}');

  /// Uploads a photo (JPEG/PNG/WebP bytes); returns its public URL.
  Future<String> uploadPhoto(
    String tree,
    List<int> bytes,
    String contentType,
  ) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/trees/$tree/photos'),
          headers: {
            'content-type': contentType,
            if (token != null) 'authorization': 'Bearer $token',
          },
          body: bytes,
        )
        .timeout(const Duration(seconds: 60));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw CloudError(res.statusCode, '${data['error'] ?? res.body}');
    }
    return data['url'] as String;
  }

  Future<void> push(String tree, List<Map<String, dynamic>> items) =>
      _send('POST', '/trees/$tree/push', {'items': items});

  /// Changes after [since]: (items, last seq, more pages waiting).
  Future<(List<Map<String, dynamic>>, int, bool)> pull(
    String tree,
    int since,
  ) async {
    final r = await _send('GET', '/trees/$tree/pull?since=$since');
    return (
      (r['items'] as List).cast<Map<String, dynamic>>(),
      r['last'] as int,
      r['more'] as bool,
    );
  }
}
