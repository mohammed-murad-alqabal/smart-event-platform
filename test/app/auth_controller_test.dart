import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../lib/app/app_models.dart';
import '../../lib/app/app_providers.dart';
import '../../lib/app/local_app_data.dart';
import '../../lib/core/database/database_constants.dart';
import '../../lib/core/cloud/cloud_auth_service.dart';
import '../../lib/core/security/password_hasher.dart';
import '../../lib/core/security/secure_session.dart';
import '../../lib/features/auth/domain/entities/user.dart';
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

final class _FakeCloudAuthService extends CloudAuthService {
  _FakeCloudAuthService(this.user);

  final User user;

  @override
  Future<User> signIn({
    required String email,
    required String password,
  }) async => user;
}

final class _OfflineCloudAuthService extends CloudAuthService {
  @override
  Future<User> signIn({
    required String email,
    required String password,
  }) async => throw const CloudAuthFailure(
    'تعذر الاتصال بالخدمات السحابية.',
    allowLocalFallback: true,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'ينشئ حساب مشارك محلياً ويستعيد الجلسة من SQLite والتخزين الآمن',
    () async {
      final database = await openTestDatabase();
      final data = LocalAppData.testing(database);
      final session = _MemorySecureSession();
      final overrides = [
        localAppDataProvider.overrideWith((ref) async => data),
        secureSessionProvider.overrideWith((ref) => session),
        cloudAuthServiceProvider.overrideWithValue(_OfflineCloudAuthService()),
      ];
      final container = ProviderContainer(overrides: overrides);
      addTearDown(container.dispose);

      final auth = container.read(authControllerProvider.notifier);
      final user = await auth.register(
        name: '  مشارك محلي  ',
        email: 'Participant@Example.test',
        phone: '+966500000001',
        password: 'SecurePass!2026',
        role: AppRole.participant,
      );

      expect(user.name, 'مشارك محلي');
      expect(user.email, 'participant@example.test');
      expect(user.phone, '+966500000001');
      expect(user.role, 'participant');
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
      expect(restoredUser?.role, 'participant');

      await auth.signOut();
      expect(session.userId, isNull);
      expect(await data.findUserById(user.id), isNotNull);
      expect(await data.auth.findCredentialByUserId(user.id), isNotNull);
      await expectLater(
        auth.signIn(email: user.email, password: 'WrongPass!2026'),
        throwsA(isA<StateError>()),
      );

      final signedIn = await auth.signIn(
        email: ' PARTICIPANT@example.test ',
        password: 'SecurePass!2026',
      );
      expect(signedIn.id, user.id);
      expect(session.userId, user.id);
    },
  );

  test(
    'يربط الحساب المحلي المؤكد بمعرف Firebase عند تطابق كلمة المرور',
    () async {
      final database = await openTestDatabase();
      final data = LocalAppData.testing(database);
      final localSession = _MemorySecureSession();
      const password = 'SecurePass!2026';
      final digest = await const PasswordHasher().hash(password);
      final localUser = User(
        id: 'local-admin',
        name: 'مدير محلي',
        email: 'admin@example.test',
        role: 'admin',
        phone: '',
        createdAt: DateTime.utc(2026, 1, 1),
      );
      await data.auth.registerWithPassword(
        user: localUser,
        salt: digest.salt,
        passwordHash: digest.hash,
      );
      final cloudUser = User(
        id: 'firebase-admin',
        name: 'مدير سحابي',
        email: localUser.email,
        role: 'admin',
        phone: '',
        createdAt: DateTime.utc(2026, 1, 2),
      );
      final container = ProviderContainer(
        overrides: [
          localAppDataProvider.overrideWith((ref) async => data),
          secureSessionProvider.overrideWith((ref) => localSession),
          cloudAuthServiceProvider.overrideWithValue(
            _FakeCloudAuthService(cloudUser),
          ),
        ],
      );
      addTearDown(container.dispose);

      final signedIn = await container
          .read(authControllerProvider.notifier)
          .signIn(email: localUser.email, password: password);

      expect(signedIn.id, cloudUser.id);
      expect(localSession.userId, cloudUser.id);
      expect(await data.findUserById(localUser.id), isNull);
      expect(await data.findUserById(cloudUser.id), isNotNull);
      expect(await data.auth.findCredentialByUserId(cloudUser.id), isNotNull);
    },
  );

  test(
    'يربط الحساب المحلي القديم بعد نجاح المصادقة السحابية حتى بلا كلمة مرور محلية',
    () async {
      final database = await openTestDatabase();
      final data = LocalAppData.testing(database);
      final localSession = _MemorySecureSession();
      final localUser = User(
        id: 'legacy-admin',
        name: 'مدير محلي قديم',
        email: 'admin@example.test',
        role: 'admin',
        phone: '',
        createdAt: DateTime.utc(2026, 1, 1),
      );
      final localUserValues = userValues(
        id: localUser.id,
        role: localUser.role,
      )..['email'] = localUser.email;
      await database.insert(
        DatabaseConstants.users,
        localUserValues,
      );
      await database.insert(
        DatabaseConstants.events,
        eventValues(id: 'legacy-event', organizerId: localUser.id),
      );
      final cloudUser = User(
        id: 'firebase-admin',
        name: 'مدير سحابي',
        email: localUser.email,
        role: 'admin',
        phone: '',
        createdAt: DateTime.utc(2026, 1, 2),
      );
      final container = ProviderContainer(
        overrides: [
          localAppDataProvider.overrideWith((ref) async => data),
          secureSessionProvider.overrideWith((ref) => localSession),
          cloudAuthServiceProvider.overrideWithValue(
            _FakeCloudAuthService(cloudUser),
          ),
        ],
      );
      addTearDown(container.dispose);

      final signedIn = await container
          .read(authControllerProvider.notifier)
          .signIn(email: localUser.email, password: 'CloudPass!2026');

      expect(signedIn.id, cloudUser.id);
      expect(localSession.userId, cloudUser.id);
      expect(await data.findUserById(localUser.id), isNull);
      expect(await data.findUserById(cloudUser.id), isNotNull);
      expect(
        (await database.findById(
          DatabaseConstants.events,
          'legacy-event',
        ))?['organizer_id'],
        cloudUser.id,
      );
      expect(await data.auth.findCredentialByUserId(cloudUser.id), isNull);
    },
  );

  test('لا يدمج الحساب المحلي عند اختلاف كلمة المرور', () async {
    final database = await openTestDatabase();
    final data = LocalAppData.testing(database);
    final localSession = _MemorySecureSession();
    const localPassword = 'LocalPass!2026';
    final digest = await const PasswordHasher().hash(localPassword);
    final localUser = User(
      id: 'local-admin',
      name: 'مدير محلي',
      email: 'admin@example.test',
      role: 'admin',
      phone: '',
      createdAt: DateTime.utc(2026, 1, 1),
    );
    await data.auth.registerWithPassword(
      user: localUser,
      salt: digest.salt,
      passwordHash: digest.hash,
    );
    final cloudUser = User(
      id: 'firebase-admin',
      name: 'مدير سحابي',
      email: localUser.email,
      role: 'admin',
      phone: '',
      createdAt: DateTime.utc(2026, 1, 2),
    );
    final container = ProviderContainer(
      overrides: [
        localAppDataProvider.overrideWith((ref) async => data),
        secureSessionProvider.overrideWith((ref) => localSession),
        cloudAuthServiceProvider.overrideWithValue(
          _FakeCloudAuthService(cloudUser),
        ),
      ],
    );
    addTearDown(container.dispose);

    await expectLater(
      container
          .read(authControllerProvider.notifier)
          .signIn(email: localUser.email, password: 'CloudPass!2026'),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('لم تُدمج بياناته'),
        ),
      ),
    );

    expect(await data.findUserById(localUser.id), isNotNull);
    expect(await data.findUserById(cloudUser.id), isNull);
    expect(localSession.userId, isNull);
  });

  test('يرفض التسجيل العام بدوري المنظم والمدير', () async {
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

    for (final role in [AppRole.organizer, AppRole.admin]) {
      await expectLater(
        container
            .read(authControllerProvider.notifier)
            .register(
              name: 'حساب جديد',
              email: '${role.name}@example.test',
              phone: '',
              password: 'SecurePass!2026',
              role: role,
            ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('يُنشئ التسجيل العام حساب مشارك فقط'),
          ),
        ),
      );
    }
    expect(await database.query(DatabaseConstants.users), isEmpty);
    expect(session.userId, isNull);
  });

  test(
    'يرفض ربط كلمة مرور بحساب محلي قديم بلا إثبات ويترك بياناته كما هي',
    () async {
      final database = await openTestDatabase();
      final data = LocalAppData.testing(database);
      await database.insert(
        DatabaseConstants.users,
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
              role: AppRole.participant,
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

  test('ينشئ المدير الأول مرة واحدة ويحفظ علامة الإغلاق محلياً', () async {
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

    expect(
      await container.read(firstAdminSetupRequiredProvider.future),
      isTrue,
    );
    final admin = await container
        .read(authControllerProvider.notifier)
        .createFirstAdmin(
          name: 'مدير الجهاز',
          email: 'ADMIN@Example.test',
          phone: '+966500000003',
          password: 'SecurePass!2026',
        );

    expect(admin.role, 'admin');
    expect(admin.email, 'admin@example.test');
    expect(session.userId, admin.id);
    final credential = await data.auth.findCredentialByUserId(admin.id);
    expect(credential, isNotNull);
    expect(credential!.passwordHash, isNot('SecurePass!2026'));
    expect(
      await container.read(firstAdminSetupRequiredProvider.future),
      isFalse,
    );
    expect(
      await database.query(
        DatabaseConstants.appSettings,
        where: 'key = ?',
        whereArgs: [DatabaseConstants.firstAdminSetupCompletedKey],
      ),
      hasLength(1),
    );

    await database.delete(
      DatabaseConstants.users,
      where: 'id = ?',
      whereArgs: [admin.id],
    );
    expect(await data.adminManagement.isFirstAdminSetupRequired(), isFalse);
  });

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
