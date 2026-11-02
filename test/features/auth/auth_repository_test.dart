import 'package:flutter_test/flutter_test.dart';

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

  test('لا يعيد بيانات اعتماد لحساب محلي قديم بلا كلمة مرور', () async {
    final database = await openTestDatabase();
    await database.insert('users', userValues());
    final repository = AuthRepositoryImpl(database);

    expect(await repository.findCredentialByUserId('user-1'), isNull);
  });
}
