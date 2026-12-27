import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/core/database/local_database.dart';
import '../../../lib/core/database/sqflite_local_database.dart';
import '../../helpers/database_test_support.dart';

void main() {
  late LocalDatabase database;

  setUp(() async {
    database = await openTestDatabase();
  });

  test('تنشئ القاعدة جميع الجداول المحلية', () async {
    final rows = await database.query(
      'sqlite_master',
      columns: ['name'],
      where: "type = 'table' AND name NOT LIKE 'sqlite_%'",
      orderBy: 'name ASC',
    );
    final names = rows.map((row) => row['name']).toSet();
    expect(
      names,
      containsAll(<Object?>[
        DatabaseConstants.users,
        DatabaseConstants.localCredentials,
        DatabaseConstants.events,
        DatabaseConstants.registrations,
        DatabaseConstants.tickets,
        DatabaseConstants.attendance,
        DatabaseConstants.rooms,
        DatabaseConstants.speakers,
        DatabaseConstants.sessions,
        DatabaseConstants.savedSessions,
        DatabaseConstants.sessionRatings,
        DatabaseConstants.sessionAttachments,
        DatabaseConstants.businessContacts,
        DatabaseConstants.deviceDatabaseImports,
        DatabaseConstants.appSettings,
      ]),
    );
    expect(names, isNot(contains(DatabaseConstants.syncOperations)));
    expect(names, isNot(contains(DatabaseConstants.syncMetadata)));
  });

  test('تربط المرفقات بالجلسة وتفرض النوع والحجم وتحذفها مع الجلسة', () async {
    await database.insert(DatabaseConstants.users, userValues());
    await database.insert(DatabaseConstants.events, eventValues());
    await database.insert(DatabaseConstants.sessions, {
      'id': 'session-attachment-test',
      'event_id': 'event-1',
      'title': 'جلسة المواد',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    final attachment = {
      'id': 'attachment-1',
      'session_id': 'session-attachment-test',
      'file_name': 'agenda.pdf',
      'extension': 'pdf',
      'mime_type': 'application/pdf',
      'size_bytes': 2048,
      'sha256': List.filled(64, 'a').join(),
      'relative_path': 'session_materials/session-attachment-test/a.pdf',
      'status': 'active',
      'created_at': '2026-05-01T09:00:00.000Z',
    };
    await database.insert(DatabaseConstants.sessionAttachments, attachment);

    await expectLater(
      database.insert(DatabaseConstants.sessionAttachments, {
        ...attachment,
        'id': 'attachment-bad-extension',
        'extension': 'exe',
        'sha256': List.filled(64, 'b').join(),
        'relative_path': 'session_materials/session-attachment-test/b.exe',
      }),
      throwsA(isA<DatabaseException>()),
    );
    await expectLater(
      database.insert(DatabaseConstants.sessionAttachments, {
        ...attachment,
        'id': 'attachment-too-large',
        'size_bytes': 25 * 1024 * 1024 + 1,
        'sha256': List.filled(64, 'c').join(),
        'relative_path': 'session_materials/session-attachment-test/c.pdf',
      }),
      throwsA(isA<DatabaseException>()),
    );

    await database.delete(
      DatabaseConstants.sessions,
      where: 'id = ?',
      whereArgs: ['session-attachment-test'],
    );
    expect(await database.query(DatabaseConstants.sessionAttachments), isEmpty);
  });

  test('تمنع التسجيل المكرر للمستخدم في الفعالية', () async {
    await database.insert(DatabaseConstants.users, userValues());
    await database.insert(DatabaseConstants.events, eventValues());
    final registration = {
      'id': 'registration-1',
      'event_id': 'event-1',
      'user_id': 'user-1',
      'created_at': '2026-04-01T09:00:00.000Z',
    };
    await database.insert(DatabaseConstants.registrations, registration);

    await expectLater(
      database.insert(DatabaseConstants.registrations, {
        ...registration,
        'id': 'registration-2',
      }),
      throwsA(isA<DatabaseException>()),
    );
  });

  test('تضيف حقول إعدادات الفعالية بالقيم الافتراضية المحافظة', () async {
    await database.insert(DatabaseConstants.users, userValues());
    await database.insert(DatabaseConstants.events, eventValues());

    final event = (await database.query(
      DatabaseConstants.events,
      where: 'id = ?',
      whereArgs: ['event-1'],
      limit: 1,
    )).single;
    expect(event['event_type'], 'conference');
    expect(event['room_count'], 1);
    expect(event['qr_enabled'], 1);
    expect(event['public_registration_enabled'], 1);
    expect(event['organizing_entity'], '');
    expect(event['purpose'], '');
    expect(event['objectives_json'], '[]');
    expect(event['target_audience'], '');
    expect(event['tracks_json'], '[]');
    expect(event['country'], '');
    expect(event['city'], '');
  });

  test('ترقية قاعدة v3 إلى المخطط الحالي غير هدامة', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final path =
        '${Directory.systemTemp.path}/smart-event-v3-${DateTime.now().microsecondsSinceEpoch}.db';
    final legacy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, _) async {
          await db.execute('''
          CREATE TABLE users (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            email TEXT NOT NULL UNIQUE,
            role TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
          await db.execute('''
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
          await db.execute('''
          CREATE TABLE registrations (
            id TEXT PRIMARY KEY,
            event_id TEXT NOT NULL,
            user_id TEXT NOT NULL,
            created_at TEXT NOT NULL,
            UNIQUE (event_id, user_id)
          )
        ''');
          await db.execute('''
          CREATE TABLE session_ratings (
            id TEXT PRIMARY KEY,
            user_id TEXT NOT NULL,
            session_id TEXT NOT NULL,
            stars INTEGER NOT NULL,
            rated_at TEXT NOT NULL,
            UNIQUE (user_id, session_id)
          )
        ''');
          await db.insert('events', {
            'id': 'legacy-event',
            'organizer_id': 'legacy-user',
            'title': 'فعالية قديمة',
            'description': '',
            'starts_at': '2026-05-01T09:00:00.000Z',
            'ends_at': '2026-05-01T10:00:00.000Z',
            'location': 'قاعة قديمة',
            'capacity': 10,
            'status': 'active',
            'created_at': '2026-01-01T09:00:00.000Z',
          });
        },
      ),
    );
    await legacy.close();

    final upgraded = SqfliteLocalDatabase(databasePath: path);
    addTearDown(() async {
      await upgraded.close();
      await databaseFactoryFfi.deleteDatabase(path);
    });
    await upgraded.open();

    final schema =
        (await upgraded.query(
              'sqlite_master',
              columns: ['sql'],
              where: "type = 'table' AND name = 'events'",
              limit: 1,
            )).single['sql']!
            as String;
    expect(schema, contains('event_type'));
    expect(schema, contains('room_count'));
    expect(schema, contains('qr_enabled'));
    expect(schema, contains('public_registration_enabled'));
    expect(schema, contains('organizing_entity'));
    expect(schema, contains('objectives_json'));
    expect(schema, contains('target_audience'));
    expect(schema, contains('tracks_json'));
    final event = (await upgraded.query('events', limit: 1)).single;
    expect(event['id'], 'legacy-event');
    expect(event['event_type'], 'conference');
    expect(event['room_count'], 1);
    expect(event['qr_enabled'], 1);
    expect(event['public_registration_enabled'], 1);
    expect(event['organizing_entity'], '');
    expect(event['objectives_json'], '[]');
    expect(event['country'], '');
    expect(event['city'], '');
    expect(event['location'], 'قاعة قديمة');
  });

  test('تمنع التقييم المكرر والحضور المكرر بقيود SQLite', () async {
    await database.insert(DatabaseConstants.users, userValues());
    await database.insert(DatabaseConstants.events, eventValues());
    await database.insert(DatabaseConstants.sessions, {
      'id': 'session-1',
      'event_id': 'event-1',
      'title': 'جلسة',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    await database.insert(DatabaseConstants.registrations, {
      'id': 'registration-1',
      'event_id': 'event-1',
      'user_id': 'user-1',
      'created_at': '2026-04-01T09:00:00.000Z',
    });
    await database.insert(DatabaseConstants.tickets, {
      'id': 'ticket-1',
      'registration_id': 'registration-1',
      'qr_nonce': 'nonce-1',
      'issued_at': '2026-04-01T09:00:00.000Z',
      'status': 'issued',
    });
    await database.insert(DatabaseConstants.attendance, {
      'id': 'attendance-1',
      'ticket_id': 'ticket-1',
      'session_id': 'session-1',
      'checked_in_at': '2026-05-01T10:05:00.000Z',
    });
    await database.insert(DatabaseConstants.sessionRatings, {
      'id': 'rating-1',
      'user_id': 'user-1',
      'session_id': 'session-1',
      'stars': 5,
      'rated_at': '2026-05-01T12:00:00.000Z',
    });

    await expectLater(
      database.insert(DatabaseConstants.attendance, {
        'id': 'attendance-2',
        'ticket_id': 'ticket-1',
        'session_id': 'session-1',
        'checked_in_at': '2026-05-01T10:06:00.000Z',
      }),
      throwsA(isA<DatabaseException>()),
    );
    await expectLater(
      database.insert(DatabaseConstants.sessionRatings, {
        'id': 'rating-2',
        'user_id': 'user-1',
        'session_id': 'session-1',
        'stars': 4,
        'rated_at': '2026-05-01T13:00:00.000Z',
      }),
      throwsA(isA<DatabaseException>()),
    );
  });
}
