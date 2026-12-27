import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/core/database/sqflite_local_database.dart';
import '../../../lib/features/admin/domain/admin_management_service.dart';
import '../../../lib/features/auth/domain/entities/user.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('ينشئ المدير الأول مرة واحدة ولا يعيد فتح الإعداد بعد حذف الحساب', () async {
    final database = await openTestDatabase();
    final service = AdminManagementService(database);
    expect(await service.isFirstAdminSetupRequired(), isTrue);

    final firstAdmin = _user('first-admin', 'first@example.test');
    await service.createFirstAdmin(
      user: firstAdmin,
      salt: 'test-salt',
      passwordHash: 'test-hash',
    );

    expect(await service.isFirstAdminSetupRequired(), isFalse);
    expect(await database.findById(DatabaseConstants.users, firstAdmin.id),
        isNotNull);
    expect(
      await database.query(
        DatabaseConstants.localCredentials,
        where: 'user_id = ?',
        whereArgs: [firstAdmin.id],
      ),
      isNotEmpty,
    );
    await expectLater(
      service.createFirstAdmin(
        user: _user('second-admin', 'second@example.test'),
        salt: 'another-salt',
        passwordHash: 'another-hash',
      ),
      throwsA(isA<AdminManagementFailure>()),
    );

    await database.delete(
      DatabaseConstants.users,
      where: 'id = ?',
      whereArgs: [firstAdmin.id],
    );
    expect(await service.isFirstAdminSetupRequired(), isFalse);
  });

  test('لا يسمح لمحاولتي تهيئة متزامنتين بإنشاء مديرين', () async {
    final database = await openTestDatabase();
    final service = AdminManagementService(database);
    final attempts = await Future.wait([
      for (var index = 1; index <= 2; index++)
        () async {
          try {
            await service.createFirstAdmin(
              user: _user('concurrent-$index', 'concurrent-$index@example.test'),
              salt: 'salt-$index',
              passwordHash: 'hash-$index',
            );
            return true;
          } on AdminManagementFailure {
            return false;
          }
        }(),
    ]);

    expect(attempts.where((created) => created), hasLength(1));
    expect(
      await database.query(
        DatabaseConstants.users,
        where: 'role = ?',
        whereArgs: ['admin'],
      ),
      hasLength(1),
    );
  });

  test('تعلّم قاعدة v9 ذات مدير قديم كمهيّأة دون إعادة طلب إعداد جديد', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final path =
        '${Directory.systemTemp.path}/smart-event-v9-admin-${DateTime.now().microsecondsSinceEpoch}.db';
    final legacy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 9,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE users (
              id TEXT PRIMARY KEY,
              role TEXT NOT NULL
            )
          ''');
          await db.insert('users', {'id': 'legacy-admin', 'role': 'admin'});
        },
      ),
    );
    await legacy.close();

    final upgraded = SqfliteLocalDatabase(databasePath: path);
    try {
      await upgraded.open();
      final service = AdminManagementService(upgraded);
      expect(await service.isFirstAdminSetupRequired(), isFalse);
      final marker = await upgraded.query(
        DatabaseConstants.appSettings,
        where: 'key = ?',
        whereArgs: [DatabaseConstants.firstAdminSetupCompletedKey],
        limit: 1,
      );
      expect(marker.single['value'], 'true');
    } finally {
      await upgraded.close();
      await databaseFactoryFfi.deleteDatabase(path);
    }
  });
}

User _user(String id, String email) => User(
  id: id,
  name: 'مدير محلي',
  email: email,
  role: 'admin',
  createdAt: DateTime.utc(2026, 1, 1),
);
