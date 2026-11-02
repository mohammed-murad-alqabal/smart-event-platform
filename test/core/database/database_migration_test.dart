import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/core/database/sqflite_local_database.dart';

void main() {
  test('يرحّل v2 إلى v3 دون فقد سجل المستخدم القديم', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final path =
        '${Directory.systemTemp.path}/smart-event-migration-${DateTime.now().microsecondsSinceEpoch}.db';
    final oldDatabase = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (database, version) async {
          await database.execute('''
            CREATE TABLE users (
              id TEXT PRIMARY KEY,
              name TEXT NOT NULL,
              email TEXT NOT NULL UNIQUE,
              role TEXT NOT NULL,
              created_at TEXT NOT NULL
            )
          ''');
          await database.insert('users', {
            'id': 'legacy-user',
            'name': 'مستخدم قديم',
            'email': 'legacy@example.test',
            'role': 'participant',
            'created_at': '2025-01-01T00:00:00.000Z',
          });
        },
      ),
    );
    await oldDatabase.close();

    final upgraded = SqfliteLocalDatabase(databasePath: path);
    try {
      await upgraded.open();
      final user = await upgraded.findById(
        DatabaseConstants.users,
        'legacy-user',
      );
      final credentialTable = await upgraded.query(
        'sqlite_master',
        columns: ['name'],
        where: "type = 'table' AND name = ?",
        whereArgs: [DatabaseConstants.localCredentials],
        limit: 1,
      );
      final credentials = await upgraded.query(
        DatabaseConstants.localCredentials,
        where: 'user_id = ?',
        whereArgs: ['legacy-user'],
        limit: 1,
      );

      expect(user?['email'], 'legacy@example.test');
      expect(user?['phone'], '');
      expect(credentialTable, hasLength(1));
      expect(credentials, isEmpty);
    } finally {
      await upgraded.close();
      await databaseFactoryFfi.deleteDatabase(path);
    }
  });
}
