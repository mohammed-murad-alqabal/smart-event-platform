import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('تتراجع المعاملة كاملة عند فشل إصدار التذكرة', () async {
    final database = await openTestDatabase();
    await database.insert(DatabaseConstants.users, userValues());
    await database.insert(DatabaseConstants.events, eventValues());

    await expectLater(
      database.transaction<void>((tx) async {
        await tx.insert(DatabaseConstants.registrations, {
          'id': 'registration-tx',
          'event_id': 'event-1',
          'user_id': 'user-1',
          'created_at': '2026-04-01T09:00:00.000Z',
        });
        await tx.insert(DatabaseConstants.tickets, {
          'id': 'ticket-tx',
          'registration_id': 'missing-registration',
          'qr_nonce': 'nonce-tx',
          'issued_at': '2026-04-01T09:00:00.000Z',
          'status': 'issued',
        });
      }),
      throwsA(isA<DatabaseException>()),
    );

    final rows = await database.query(
      DatabaseConstants.registrations,
      where: 'id = ?',
      whereArgs: ['registration-tx'],
    );
    expect(rows, isEmpty);
  });
}
