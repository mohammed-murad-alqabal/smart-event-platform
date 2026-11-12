import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/core/database/sqflite_local_database.dart';

void main() {
  test('يرحّل v2 إلى v8 دون فقد سجلات المستخدم والفعالية والجلسة القديمة', () async {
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
            'latitude': 24.7136,
            'longitude': 46.6753,
            'capacity': 20,
            'status': 'active',
            'created_at': '2025-01-01T00:00:00.000Z',
          });
          await database.execute('''
            CREATE TABLE sessions (
              id TEXT PRIMARY KEY,
              event_id TEXT NOT NULL,
              title TEXT NOT NULL,
              description TEXT NOT NULL DEFAULT '',
              starts_at TEXT NOT NULL,
              ends_at TEXT NOT NULL
            )
          ''');
          await database.insert('sessions', {
            'id': 'legacy-session',
            'event_id': 'legacy-event',
            'title': 'جلسة محفوظة',
            'description': '',
            'starts_at': '2026-05-01T10:00:00.000Z',
            'ends_at': '2026-05-01T11:00:00.000Z',
          });
          await database.execute('''
            CREATE TABLE registrations (
              id TEXT PRIMARY KEY,
              event_id TEXT NOT NULL,
              user_id TEXT NOT NULL,
              created_at TEXT NOT NULL,
              UNIQUE (event_id, user_id)
            )
          ''');
          await database.execute('''
            CREATE TABLE session_ratings (
              id TEXT PRIMARY KEY,
              user_id TEXT NOT NULL,
              session_id TEXT NOT NULL,
              stars INTEGER NOT NULL,
              rated_at TEXT NOT NULL,
              UNIQUE (user_id, session_id)
            )
          ''');
          await database.insert('registrations', {
            'id': 'legacy-registration',
            'event_id': 'legacy-event',
            'user_id': 'legacy-user',
            'created_at': '2025-01-02T00:00:00.000Z',
          });
          await database.insert('session_ratings', {
            'id': 'legacy-rating',
            'user_id': 'legacy-user',
            'session_id': 'legacy-session',
            'stars': 4,
            'rated_at': '2026-05-01T12:00:00.000Z',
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
      expect(event?['organizing_entity'], '');
      expect(event?['purpose'], '');
      expect(event?['objectives_json'], '[]');
      expect(event?['target_audience'], '');
      expect(event?['tracks_json'], '[]');
      expect(event?['country'], '');
      expect(event?['city'], '');
      expect(event?['location'], 'قاعة قديمة');
      expect(event?['latitude'], 24.7136);
      expect(event?['longitude'], 46.6753);
      expect(credentialTable, hasLength(1));
      expect(credentials, isEmpty);
      expect(
        await upgraded.findById(
          DatabaseConstants.registrations,
          'legacy-registration',
        ),
        containsPair('event_id', 'legacy-event'),
      );
      expect(
        await upgraded.findById(
          DatabaseConstants.sessionRatings,
          'legacy-rating',
        ),
        containsPair('stars', 4),
      );
      final scaleIndexes = await upgraded.query(
        'sqlite_master',
        columns: ['name'],
        where: "type = 'index' AND name IN (?, ?)",
        whereArgs: [
          'idx_registrations_event_created',
          'idx_session_ratings_session',
        ],
      );
      expect(scaleIndexes.map((row) => row['name']).toSet(), {
        'idx_registrations_event_created',
        'idx_session_ratings_session',
      });
      final legacySession = await upgraded.findById(
        DatabaseConstants.sessions,
        'legacy-session',
      );
      expect(legacySession?['title'], 'جلسة محفوظة');
      await upgraded.insert(DatabaseConstants.sessionAttachments, {
        'id': 'migrated-attachment',
        'session_id': 'legacy-session',
        'file_name': 'slides.pptx',
        'extension': 'pptx',
        'mime_type': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
        'size_bytes': 512,
        'sha256': List.filled(64, 'd').join(),
        'relative_path': 'session_materials/legacy-session/slides.pptx',
        'created_at': '2026-05-01T09:00:00.000Z',
      });
      await upgraded.delete(
        DatabaseConstants.sessions,
        where: 'id = ?',
        whereArgs: ['legacy-session'],
      );
      expect(
        await upgraded.query(DatabaseConstants.sessionAttachments),
        isEmpty,
      );
    } finally {
      await upgraded.close();
      await databaseFactoryFfi.deleteDatabase(path);
    }
  });
}
