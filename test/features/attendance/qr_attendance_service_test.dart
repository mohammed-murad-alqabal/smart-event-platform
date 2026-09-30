import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/features/attendance/data/services/qr_attendance_service.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('يفك nonce من النص الخام وURI وJSON ويرفض القيم غير الآمنة', () {
    expect(TicketQrPayload.parse('nonce-123456')?.nonce, 'nonce-123456');
    expect(
      TicketQrPayload.parse('smart-event://ticket?nonce=nonce-123456')?.nonce,
      'nonce-123456',
    );
    expect(
      TicketQrPayload.parse('{"nonce":"nonce-123456"}')?.nonce,
      'nonce-123456',
    );
    expect(TicketQrPayload.parse('not valid value'), isNull);
    expect(TicketQrPayload.parse(null), isNull);
  });

  test('يتحقق من التذكرة ويسجل الحضور مرة واحدة داخل SQLite', () async {
    final database = await openTestDatabase();
    await database.insert(
      DatabaseConstants.users,
      userValues(id: 'organizer-1', role: 'organizer'),
    );
    await database.insert(
      DatabaseConstants.users,
      userValues(id: 'participant-1'),
    );
    await database.insert(
      DatabaseConstants.events,
      eventValues(id: 'event-1', organizerId: 'organizer-1'),
    );
    await database.insert(DatabaseConstants.sessions, {
      'id': 'session-1',
      'event_id': 'event-1',
      'title': 'جلسة اختبار',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    await database.insert(DatabaseConstants.registrations, {
      'id': 'registration-1',
      'event_id': 'event-1',
      'user_id': 'participant-1',
      'created_at': '2026-04-01T09:00:00.000Z',
    });
    await database.insert(DatabaseConstants.tickets, {
      'id': 'ticket-1',
      'registration_id': 'registration-1',
      'qr_nonce': 'nonce-123456',
      'issued_at': '2026-04-01T09:00:00.000Z',
      'status': 'issued',
    });
    final service = QrAttendanceService(database);
    final result = await service.checkIn(
      rawValue: 'nonce-123456',
      sessionId: 'session-1',
      organizerId: 'organizer-1',
    );
    expect(result.userName, 'مستخدم اختبار');
    expect(await database.query(DatabaseConstants.attendance), hasLength(1));
    await expectLater(
      service.checkIn(
        rawValue: 'nonce-123456',
        sessionId: 'session-1',
        organizerId: 'organizer-1',
      ),
      throwsA(isA<QrAttendanceFailure>()),
    );
    expect(await database.query(DatabaseConstants.attendance), hasLength(1));
  });

  test('يرفض استخدام التذكرة في جلسة فعالية أخرى أو فعالية منتهية', () async {
    final database = await openTestDatabase();
    await database.insert(
      DatabaseConstants.users,
      userValues(id: 'organizer-1', role: 'organizer'),
    );
    await database.insert(
      DatabaseConstants.users,
      userValues(id: 'participant-1'),
    );
    await database.insert(
      DatabaseConstants.events,
      eventValues(id: 'event-1', organizerId: 'organizer-1'),
    );
    await database.insert(
      DatabaseConstants.events,
      eventValues(id: 'event-2', organizerId: 'organizer-1'),
    );
    await database.insert(DatabaseConstants.sessions, {
      'id': 'session-2',
      'event_id': 'event-2',
      'title': 'جلسة أخرى',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    await database.insert(DatabaseConstants.registrations, {
      'id': 'registration-1',
      'event_id': 'event-1',
      'user_id': 'participant-1',
      'created_at': '2026-04-01T09:00:00.000Z',
    });
    await database.insert(DatabaseConstants.tickets, {
      'id': 'ticket-1',
      'registration_id': 'registration-1',
      'qr_nonce': 'nonce-123456',
      'issued_at': '2026-04-01T09:00:00.000Z',
      'status': 'issued',
    });
    final service = QrAttendanceService(database);
    await expectLater(
      service.checkIn(
        rawValue: 'nonce-123456',
        sessionId: 'session-2',
        organizerId: 'organizer-1',
      ),
      throwsA(isA<QrAttendanceFailure>()),
    );
    await database.update(
      DatabaseConstants.events,
      {'status': 'completed'},
      where: 'id = ?',
      whereArgs: ['event-1'],
    );
    await database.insert(DatabaseConstants.sessions, {
      'id': 'session-1',
      'event_id': 'event-1',
      'title': 'جلسة منتهية',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    await expectLater(
      service.checkIn(
        rawValue: 'nonce-123456',
        sessionId: 'session-1',
        organizerId: 'organizer-1',
      ),
      throwsA(isA<QrAttendanceFailure>()),
    );
  });
}
