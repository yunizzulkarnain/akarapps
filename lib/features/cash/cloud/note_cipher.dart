import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Encrypts entry notes before they leave the phone.
///
/// - Key = PBKDF2-SHA256(notes password, salt, 100k rounds) -> 256-bit key.
///   The salt is stored in the cloud (not secret) so the web view can make
///   the same key from the same password.
/// - Each note: AES-256-GCM with a fresh random nonce.
///   Stored as "enc1:" + base64(nonce 12 bytes + ciphertext + tag 16 bytes).
/// The cloud only ever sees the "enc1:..." text. Lose the password = notes
/// in the cloud cannot be read (the phone still has them in plain text).
class NoteCipher {
  static const prefix = 'enc1:';
  static const _checkText = 'akarcash-ok';
  static final _aes = AesGcm.with256bits();

  final SecretKey _key;
  NoteCipher._(this._key);

  /// From saved key bytes (kept in the phone's secure storage).
  factory NoteCipher.fromKeyBytes(List<int> bytes) =>
      NoteCipher._(SecretKey(bytes));

  Future<List<int>> keyBytes() => _key.extractBytes();

  static Future<NoteCipher> fromPassword(
    String password,
    List<int> salt, {
    int rounds = 100000,
  }) async {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: rounds,
      bits: 256,
    );
    final key = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    return NoteCipher._(key);
  }

  static List<int> newSalt() => SecretKeyData.random(length: 16).bytes;

  Future<String> encrypt(String plain) async {
    if (plain.isEmpty) return '';
    final box = await _aes.encrypt(utf8.encode(plain), secretKey: _key);
    return prefix + base64Encode(box.concatenation());
  }

  /// Receipt files: nonce (12) + ciphertext + tag (16), same key as notes.
  Future<Uint8List> encryptBytes(List<int> plain) async {
    final box = await _aes.encrypt(plain, secretKey: _key);
    return Uint8List.fromList(box.concatenation());
  }

  Future<Uint8List> decryptBytes(List<int> stored) async {
    final box = SecretBox.fromConcatenation(
      stored,
      nonceLength: 12,
      macLength: 16,
    );
    return Uint8List.fromList(await _aes.decrypt(box, secretKey: _key));
  }

  /// Plain text in = plain text out (old or unencrypted data).
  /// Throws if the password is wrong.
  Future<String> decrypt(String stored) async {
    if (!stored.startsWith(prefix)) return stored;
    final box = SecretBox.fromConcatenation(
      base64Decode(stored.substring(prefix.length)),
      nonceLength: 12,
      macLength: 16,
    );
    return utf8.decode(await _aes.decrypt(box, secretKey: _key));
  }

  /// A small encrypted sample saved in the cloud, to tell a wrong password
  /// from a right one.
  Future<String> makeCheck() => encrypt(_checkText);

  Future<bool> passesCheck(String check) async {
    try {
      return await decrypt(check) == _checkText;
    } catch (_) {
      return false;
    }
  }

  static Uint8List bytes(String b64) => base64Decode(b64);
}
