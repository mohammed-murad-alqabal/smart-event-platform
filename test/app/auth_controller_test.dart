import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_models.dart';
import '../../lib/app/app_providers.dart';
import '../../lib/app/local_app_data.dart';
import '../../lib/core/security/secure_session.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../../lib/features/auth/domain/repositories/cloud_auth_repository.dart';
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

final class _Credentials {
  const _Credentials({required this.password, required this.user});

  final String password;
  final User user;
}

final class _FakeCloudAuthRepository implements CloudAuthRepository {
  final _accounts = <String, _Credentials>{};
  final _stateChanges = StreamController<User?>.broadcast(sync: true);
  final resetEmails = <String>[];
  User? _currentUser;
  String? lastRequestedRole;

  @override
  Stream<User?> watchAuthState() async* {
    yield _currentUser;
    yield* _stateChanges.stream;
  }

  @override
  Future<User> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String requestedRole,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (_accounts.containsKey(normalizedEmail)) {
      throw StateError('يوجد حساب مسجل بهذا البريد الإلكتروني.');
    }
    final user = User(
      id: 'firebase-${_accounts.length + 1}',
      name: name.trim(),
      email: normalizedEmail,
      phone: phone.trim(),
      role: 'participant',
      createdAt: DateTime.utc(2026, 11, 2),
    );
    _accounts[normalizedEmail] = _Credentials(password: password, user: user);
    lastRequestedRole = requestedRole;
    _currentUser = user;
    _stateChanges.add(user);
    return user;
  }

  @override
  Future<User> signIn({required String email, required String password}) async {
    final credentials = _accounts[email.trim().toLowerCase()];
    if (credentials == null || credentials.password != password) {
      throw StateError('البريد الإلكتروني أو كلمة المرور غير صحيحة.');
    }
    _currentUser = credentials.user;
    _stateChanges.add(_currentUser);
    return credentials.user;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    resetEmails.add(email.trim().toLowerCase());
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _stateChanges.add(null);
  }

  Future<void> dispose() => _stateChanges.close();
}

void main() {
  test(
    'يسجل عبر Firebase ويخزن ملفاً محلياً دون كلمة المرور أو منح دور المنظم',
    () async {
      final database = await openTestDatabase();
      final data = LocalAppData.testing(database);
      final session = _MemorySecureSession();
      final cloudAuth = _FakeCloudAuthRepository();
      final container = ProviderContainer(
        overrides: [
          localAppDataProvider.overrideWith((ref) async => data),
          secureSessionProvider.overrideWith((ref) => session),
          cloudAuthRepositoryProvider.overrideWith((ref) => cloudAuth),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(cloudAuth.dispose);

      final auth = container.read(authControllerProvider.notifier);
      final user = await auth.register(
        name: '  مستخدم تجريبي  ',
        email: 'Person@Example.test',
        phone: '+966500000001',
        password: 'SecurePass!2026',
        role: AppRole.organizer,
      );

      expect(user.name, 'مستخدم تجريبي');
      expect(user.email, 'person@example.test');
      expect(user.phone, '+966500000001');
      expect(user.role, 'participant');
      expect(cloudAuth.lastRequestedRole, 'organizer');
      expect(session.userId, isNull);
      expect(await data.findUserById(user.id), isNotNull);
      expect(await data.auth.findCredentialByUserId(user.id), isNull);

      await auth.sendPasswordResetEmail(user.email);
      expect(cloudAuth.resetEmails, ['person@example.test']);

      await auth.signOut();
      expect(session.userId, isNull);
      await expectLater(
        auth.signIn(email: user.email, password: 'WrongPass!2026'),
        throwsA(isA<StateError>()),
      );

      final signedIn = await auth.signIn(
        email: ' PERSON@example.test ',
        password: 'SecurePass!2026',
      );
      expect(signedIn.id, user.id);
      expect(session.userId, isNull);
    },
  );

  test('يبقي جلسة الزائر محلية ويمسحها عند تسجيل الخروج', () async {
    final database = await openTestDatabase();
    final data = LocalAppData.testing(database);
    final session = _MemorySecureSession();
    final cloudAuth = _FakeCloudAuthRepository();
    final container = ProviderContainer(
      overrides: [
        localAppDataProvider.overrideWith((ref) async => data),
        secureSessionProvider.overrideWith((ref) => session),
        cloudAuthRepositoryProvider.overrideWith((ref) => cloudAuth),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(cloudAuth.dispose);

    final auth = container.read(authControllerProvider.notifier);
    final guest = await auth.signInAsGuest();
    expect(guest.id, startsWith('guest-'));
    expect(session.userId, guest.id);
    expect(await data.findUserById(guest.id), isNotNull);

    await auth.signOut();
    expect(session.userId, isNull);
  });
}
