import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

final class PasswordDigest {
  const PasswordDigest({required this.salt, required this.hash});

  final String salt;
  final String hash;
}

/// Local-only password hashing. The raw password is never written to SQLite.
final class PasswordHasher {
  const PasswordHasher();

  static const int iterations = 120000;
  static const int saltLength = 16;

  Pbkdf2 get _algorithm =>
      Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: iterations, bits: 256);

  Future<PasswordDigest> hash(String password) async {
    final random = Random.secure();
    final saltBytes = List<int>.generate(
      saltLength,
      (_) => random.nextInt(256),
    );
    final key = await _algorithm.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: saltBytes,
    );
    return PasswordDigest(
      salt: base64Url.encode(saltBytes),
      hash: base64Url.encode(await key.extractBytes()),
    );
  }

  Future<bool> verify({
    required String password,
    required String salt,
    required String expectedHash,
  }) async {
    try {
      final saltBytes = base64Url.decode(salt);
      final expectedBytes = base64Url.decode(expectedHash);
      final key = await _algorithm.deriveKey(
        secretKey: SecretKey(utf8.encode(password)),
        nonce: saltBytes,
      );
      final actualBytes = await key.extractBytes();
      if (actualBytes.length != expectedBytes.length) return false;
      var difference = 0;
      for (var index = 0; index < actualBytes.length; index++) {
        difference |= actualBytes[index] ^ expectedBytes[index];
      }
      return difference == 0;
    } on FormatException {
      return false;
    }
  }
}
