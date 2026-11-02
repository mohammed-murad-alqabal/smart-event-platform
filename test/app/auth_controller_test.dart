import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_models.dart';
import '../../lib/app/app_providers.dart';
import '../../lib/app/local_app_data.dart';
import '../../lib/core/security/secure_session.dart';
import '../helpers/database_test_support.dart';

final class _MemorySecureSession implements SecureSession {
  String? userId;

  @override
  Future<void> clear() async => userId = null;

  @override
  Future<String?> readUserId() async => userId;

  @override
  Future<void> saveUserId(String value) async => userId = value;
}

void main() {
  test('يسجل الحساب محلياً ويتحقق من كلمة المرور والدور المخزن', () async {
    final database = await openTestDatabase();
    final data = LocalAppData.testing(database);
    final session = _MemorySecureSession();
    final container = ProviderContainer(
      overrides: [
        localAppDataProvider.overrideWith((ref) async => data),
        secureSessionProvider.overrideWith((ref) => session),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(database.close);

    final auth = container.read(authControllerProvider.notifier);
    final user = await auth.register(
      name: '  مستخدم تجريبي  ',
      email: 'Person@Example.test',
      phone: '+966500000001',
      password: 'SecurePass!2026',
      role: AppRole.participant,
    );

    expect(user.name, 'مستخدم تجريبي');
    expect(user.email, 'person@example.test');
    expect(user.phone, '+966500000001');
    expect(session.userId, user.id);

    await auth.signOut();
    expect(session.userId, isNull);
    await expectLater(
      auth.signIn(
        email: user.email,
        password: 'WrongPass!2026',
        role: AppRole.participant,
      ),
      throwsA(isA<StateError>()),
    );
    expect(session.userId, isNull);

    final signedIn = await auth.signIn(
      email: ' PERSON@example.test ',
      password: 'SecurePass!2026',
      role: AppRole.participant,
    );
    expect(signedIn.id, user.id);
    expect(session.userId, user.id);

    await auth.signOut();
    await expectLater(
      auth.signIn(
        email: user.email,
        password: 'SecurePass!2026',
        role: AppRole.organizer,
      ),
      throwsA(isA<StateError>()),
    );
  });
}
