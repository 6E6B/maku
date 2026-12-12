import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// The sync code is the account: 20 random characters (100 bits) in
/// Crockford's base 32, shown as `7KQF2-M9XHD-04TBV-RW6NE`. Two keys come
/// out of it: one the server knows the account by, and one that encrypts the
/// library before it leaves the device. The server never sees the second.
abstract final class SyncCode {
  static const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  static const length = 20;

  /// A new code, from the system's secure random source.
  static String generate([Random? random]) {
    final r = random ?? Random.secure();
    return format(List.generate(length, (_) => _alphabet[r.nextInt(32)]).join());
  }

  /// [input] as a code, or null when it isn't one. Case, spaces and dashes
  /// don't matter, and the letters people mix up with digits read as those.
  static String? normalize(String input) {
    final s = input.toUpperCase().replaceAll(RegExp(r'[\s\-_.]'), '').replaceAll('O', '0').replaceAll(RegExp('[IL]'), '1');
    if (s.length != length || s.split('').any((c) => !_alphabet.contains(c))) return null;
    return s;
  }

  /// [code] in groups of five.
  static String format(String code) {
    final s = normalize(code) ?? code;
    return [for (var i = 0; i < s.length; i += 5) s.substring(i, min(i + 5, s.length))].join('-');
  }
}

/// The two keys a sync code makes.
class SyncKeys {
  SyncKeys._(this.token, this._key);

  /// Sent to the server as the bearer token. It names the account; the server
  /// keeps only a hash of it.
  final String token;
  final SecretKey _key;

  static final _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
  static final _salt = utf8.encode('maku-sync-v1');
  static final _aes = AesGcm.with256bits();

  /// The header every encrypted library starts with: format and version.
  static final _magic = utf8.encode('MKS1');

  static Future<SyncKeys> derive(String code) async {
    final normalized = SyncCode.normalize(code);
    if (normalized == null) throw ArgumentError.value(code, 'code', 'not a sync code');
    final secret = SecretKey(utf8.encode(normalized));
    Future<List<int>> part(String info) async => (await _hkdf.deriveKey(secretKey: secret, nonce: _salt, info: utf8.encode(info))).extractBytes();
    final token = base64Url.encode(await part('server')).replaceAll('=', '');
    return SyncKeys._(token, SecretKey(await part('library')));
  }

  /// [json], compressed and encrypted.
  Future<Uint8List> seal(Object? json) async {
    final plain = gzip.encode(utf8.encode(jsonEncode(json)));
    final box = await _aes.encrypt(plain, secretKey: _key, aad: _magic);
    return Uint8List.fromList([..._magic, ...box.nonce, ...box.cipherText, ...box.mac.bytes]);
  }

  /// What [seal] made. Throws [SyncSealException] when [bytes] weren't
  /// sealed with this code or were changed.
  Future<Object?> open(List<int> bytes) async {
    final nonce = _aes.nonceLength;
    const mac = 16;
    if (bytes.length < _magic.length + nonce + mac || !_starts(bytes, _magic)) throw const SyncSealException();
    final box = SecretBox(
      bytes.sublist(_magic.length + nonce, bytes.length - mac),
      nonce: bytes.sublist(_magic.length, _magic.length + nonce),
      mac: Mac(bytes.sublist(bytes.length - mac)),
    );
    try {
      final plain = await _aes.decrypt(box, secretKey: _key, aad: _magic);
      return jsonDecode(utf8.decode(gzip.decode(plain)));
    } on Object {
      // Wrong code, tampered with, or not gzip and JSON inside.
      throw const SyncSealException();
    }
  }

  static bool _starts(List<int> bytes, List<int> prefix) {
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }
}

class SyncSealException implements Exception {
  const SyncSealException();
}
