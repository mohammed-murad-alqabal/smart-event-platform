import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/security/password_hasher.dart';

void main() {
  const hasher = PasswordHasher();

  test('يخزن ملحاً واشتقاقاً لا كلمة المرور الخام', () async {
    const password = 'SecurePass!2026';
    final digest = await hasher.hash(password);

    expect(digest.salt, isNot(equals(password)));
    expect(digest.hash, isNot(equals(password)));
    expect(
      await hasher.verify(
        password: password,
        salt: digest.salt,
        expectedHash: digest.hash,
      ),
      isTrue,
    );
  });

  test('يرفض كلمة مرور خاطئة وملحاً أو اشتقاقاً تالفاً', () async {
    final digest = await hasher.hash('SecurePass!2026');

    expect(
      await hasher.verify(
        password: 'WrongPass!2026',
        salt: digest.salt,
        expectedHash: digest.hash,
      ),
      isFalse,
    );
    expect(
      await hasher.verify(
        password: 'SecurePass!2026',
        salt: 'not-base64',
        expectedHash: digest.hash,
      ),
      isFalse,
    );
  });

  test('ينشئ أملاحاً عشوائية مستقلة للحسابات', () async {
    final first = await hasher.hash('SecurePass!2026');
    final second = await hasher.hash('SecurePass!2026');

    expect(first.salt, isNot(second.salt));
    expect(first.hash, isNot(second.hash));
  });
}
