import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/core/database/local_database.dart';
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
        DatabaseConstants.businessContacts,
        DatabaseConstants.syncOperations,
        DatabaseConstants.syncMetadata,
      ]),
    );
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
