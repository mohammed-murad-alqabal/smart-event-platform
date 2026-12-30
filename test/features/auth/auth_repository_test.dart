import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/features/auth/data/repositories/auth_repository_impl.dart';
import '../../../lib/features/auth/domain/entities/user.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('يسترجع المستخدم بالبريد ويحتفظ بدوره', () async {
    final database = await openTestDatabase();
    await database.insert(
      'users',
      userValues(id: 'organizer-1', role: 'organizer'),
    );

    final repository = AuthRepositoryImpl(database);
    final user = await repository.findByEmail('organizer-1@example.test');

    expect(user?.id, 'organizer-1');
    expect(user?.role, 'organizer');
  });

  test('يعيد null لبريد غير موجود', () async {
    final database = await openTestDatabase();
    final repository = AuthRepositoryImpl(database);

    expect(await repository.findByEmail('missing@example.test'), isNull);
  });

  test('يحدّث ملف المستخدم المحلي عند وصول بيانات الحساب الأحدث', () async {
    final database = await openTestDatabase();
    await database.insert('users', userValues(id: 'user-1'));
    final repository = AuthRepositoryImpl(database);

    await repository.saveUser(
      User(
        id: 'user-1',
        name: 'الاسم السحابي الأحدث',
        email: 'user-1@example.test',
        phone: '+967700000000',
        role: 'organizer',
        createdAt: DateTime.utc(2026, 1, 1),
      ),
    );

    final stored = await repository.findByEmail('user-1@example.test');
    expect(stored?.name, 'الاسم السحابي الأحدث');
    expect(stored?.role, 'organizer');
    expect(stored?.phone, '+967700000000');
  });

  test('يحفظ الحساب وبيانات اعتماد مشتقة في معاملة واحدة', () async {
    final database = await openTestDatabase();
    final repository = AuthRepositoryImpl(database);
    final user = User(
      id: 'secure-user',
      name: 'مستخدم آمن',
      email: 'secure@example.test',
      phone: '+966500000000',
      role: 'participant',
      createdAt: DateTime.utc(2026, 1, 1),
    );

    await repository.registerWithPassword(
      user: user,
      salt: 'salt-value',
      passwordHash: 'derived-value',
    );

    final storedUser = await repository.findByEmail(user.email);
    final credential = await repository.findCredentialByUserId(user.id);
    expect(storedUser?.phone, user.phone);
    expect(credential?.salt, 'salt-value');
    expect(credential?.passwordHash, 'derived-value');
    expect(credential?.passwordHash, isNot('SecurePass!2026'));
  });

  test(
    'يربط الحساب المحلي المؤكد بمعرف Firebase ويحفظ بياناته التابعة',
    () async {
      final database = await openTestDatabase();
      final localUser = userValues(id: 'local-admin', role: 'admin')
        ..['email'] = 'shared@example.test';
      await database.insert(DatabaseConstants.users, localUser);
      await database.insert(DatabaseConstants.localCredentials, {
        'user_id': 'local-admin',
        'salt': 'salt-value',
        'password_hash': 'derived-value',
        'created_at': '2026-01-01T09:00:00.000Z',
      });
      await database.insert(
        DatabaseConstants.events,
        eventValues(id: 'managed-event', organizerId: 'local-admin'),
      );

      final repository = AuthRepositoryImpl(database);
      final cloudUser = User(
        id: 'firebase-admin',
        name: 'مدير سحابي',
        email: 'shared@example.test',
        role: 'admin',
        phone: '',
        createdAt: DateTime.utc(2026, 1, 2),
      );
      await repository.migrateLocalIdentityToCloud(
        localUserId: 'local-admin',
        cloudUser: cloudUser,
      );

      expect((await repository.findByEmail(cloudUser.email))?.id, cloudUser.id);
      expect(
        await database.findById(DatabaseConstants.users, 'local-admin'),
        isNull,
      );
      expect(
        (await database.findById(
          DatabaseConstants.events,
          'managed-event',
        ))?['organizer_id'],
        cloudUser.id,
      );
      expect(
        (await repository.findCredentialByUserId(cloudUser.id))?.passwordHash,
        'derived-value',
      );
    },
  );

  test('لا يعيد بيانات اعتماد لحساب محلي قديم بلا كلمة مرور', () async {
    final database = await openTestDatabase();
    await database.insert('users', userValues());
    final repository = AuthRepositoryImpl(database);

    expect(await repository.findCredentialByUserId('user-1'), isNull);
  });
}
