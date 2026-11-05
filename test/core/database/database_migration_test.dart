import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/core/database/sqflite_local_database.dart';

void main() {
  test('يرحّل v2 إلى v5 دون فقد سجلات المستخدم والفعالية القديمة', () async {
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
          await database.execute('''
            CREATE TABLE events (
              id TEXT PRIMARY KEY,
              organizer_id TEXT NOT NULL,
              title TEXT NOT NULL,
              description TEXT NOT NULL DEFAULT '',
              starts_at TEXT NOT NULL,
              ends_at TEXT NOT NULL,
              registration_closes_at TEXT,
              location TEXT NOT NULL,
              latitude REAL,
              longitude REAL,
              capacity INTEGER NOT NULL,
              status TEXT NOT NULL,
              created_at TEXT NOT NULL
            )
          ''');
          await database.insert('events', {
            'id': 'legacy-event',
            'organizer_id': 'legacy-user',
            'title': 'فعالية قديمة',
            'starts_at': '2026-05-01T09:00:00.000Z',
            'ends_at': '2026-05-01T10:00:00.000Z',
            'location': 'قاعة قديمة',
            'capacity': 20,
            'status': 'active',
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
      final event = await upgraded.findById(
        DatabaseConstants.events,
        'legacy-event',
      );
      expect(event?['event_type'], 'conference');
      expect(event?['room_count'], 1);
      expect(event?['qr_enabled'], 1);
      expect(event?['public_registration_enabled'], 1);
      expect(event?['registered_count'], 0);
      expect(event?['is_published'], 0);
      expect(credentialTable, hasLength(1));
      expect(credentials, isEmpty);
    } finally {
      await upgraded.close();
      await databaseFactoryFfi.deleteDatabase(path);
    }
  });
}
