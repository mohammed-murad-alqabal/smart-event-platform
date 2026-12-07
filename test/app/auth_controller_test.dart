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
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'ينشئ حساب منظم محلياً ويستعيد الجلسة من SQLite والتخزين الآمن',
    () async {
      final database = await openTestDatabase();
      final data = LocalAppData.testing(database);
      final session = _MemorySecureSession();
      final overrides = [
        localAppDataProvider.overrideWith((ref) async => data),
        secureSessionProvider.overrideWith((ref) => session),
      ];
      final container = ProviderContainer(overrides: overrides);
      addTearDown(container.dispose);

      final auth = container.read(authControllerProvider.notifier);
      final user = await auth.register(
        name: '  منظم محلي  ',
        email: 'Organizer@Example.test',
        phone: '+966500000001',
        password: 'SecurePass!2026',
        role: AppRole.organizer,
      );

      expect(user.name, 'منظم محلي');
      expect(user.email, 'organizer@example.test');
      expect(user.phone, '+966500000001');
      expect(user.role, 'organizer');
      expect(session.userId, user.id);
      expect(await data.findUserById(user.id), isNotNull);

      final credential = await data.auth.findCredentialByUserId(user.id);
      expect(credential, isNotNull);
      expect(credential!.salt, isNotEmpty);
      expect(credential.passwordHash, isNotEmpty);
      expect(credential.passwordHash, isNot('SecurePass!2026'));

      final restoredContainer = ProviderContainer(overrides: overrides);
      addTearDown(restoredContainer.dispose);
      final restoredUser = await restoredContainer.read(
        currentUserProvider.future,
      );
      expect(restoredUser?.id, user.id);
      expect(restoredUser?.role, 'organizer');

      await auth.signOut();
      expect(session.userId, isNull);
      expect(await data.findUserById(user.id), isNotNull);
      expect(await data.auth.findCredentialByUserId(user.id), isNotNull);
      await expectLater(
        auth.signIn(email: user.email, password: 'WrongPass!2026'),
        throwsA(isA<StateError>()),
      );

      final signedIn = await auth.signIn(
        email: ' ORGANIZER@example.test ',
        password: 'SecurePass!2026',
      );
      expect(signedIn.id, user.id);
      expect(session.userId, user.id);
    },
  );

  test(
    'يرفض ربط كلمة مرور بحساب محلي قديم بلا إثبات ويترك بياناته كما هي',
    () async {
      final database = await openTestDatabase();
      final data = LocalAppData.testing(database);
      await database.insert(
        'users',
        userValues(id: 'legacy-participant', role: 'participant'),
      );
      final session = _MemorySecureSession();
      final container = ProviderContainer(
        overrides: [
          localAppDataProvider.overrideWith((ref) async => data),
          secureSessionProvider.overrideWith((ref) => session),
        ],
      );
      addTearDown(container.dispose);

      await expectLater(
        container
            .read(authControllerProvider.notifier)
            .register(
              name: 'اسم بديل لا يستبدل الملف القديم',
              email: 'LEGACY-PARTICIPANT@example.test',
              phone: '+966500000002',
              password: 'ImportedPass!2026',
              role: AppRole.organizer,
            ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('لا يمكن ربطه تلقائياً'),
          ),
        ),
      );

      final preserved = await data.findUserById('legacy-participant');
      expect(preserved?.role, 'participant');
      expect(preserved?.name, 'مستخدم اختبار');
      expect(session.userId, isNull);
      expect(
        await data.auth.findCredentialByUserId('legacy-participant'),
        isNull,
      );
    },
  );

  test('يبقي حساب الزائر محلياً ويمسح الجلسة فقط عند تسجيل الخروج', () async {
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

    final auth = container.read(authControllerProvider.notifier);
    final guest = await auth.signInAsGuest();
    expect(guest.id, startsWith('guest-'));
    expect(session.userId, guest.id);
    expect(await data.findUserById(guest.id), isNotNull);

    await auth.signOut();
    expect(session.userId, isNull);
    expect(await data.findUserById(guest.id), isNotNull);
  });
}
