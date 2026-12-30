import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/features/attendance/data/services/qr_attendance_service.dart';
import '../../../lib/features/auth/domain/entities/user.dart';
import '../../helpers/database_test_support.dart';

final organizer = User(
  id: 'organizer-1',
  name: 'منظم الاختبار',
  email: 'organizer@example.test',
  role: 'organizer',
  createdAt: DateTime.utc(2026),
);

final participant = User(
  id: 'participant-1',
  name: 'مشارك الاختبار',
  email: 'participant@example.test',
  role: 'participant',
  createdAt: DateTime.utc(2026),
);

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

  test('يتحقق من الدور والملكية ويسجل الحضور مرة واحدة داخل SQLite', () async {
    final database = await openTestDatabase();
    await database.insert(
      DatabaseConstants.users,
      userValues(id: organizer.id, role: 'organizer'),
    );
    await database.insert(
      DatabaseConstants.users,
      userValues(id: participant.id),
    );
    await database.insert(
      DatabaseConstants.events,
      eventValues(id: 'event-1', organizerId: organizer.id),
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
      'user_id': participant.id,
      'created_at': '2026-04-01T09:00:00.000Z',
    });
    await database.insert(DatabaseConstants.tickets, {
      'id': 'ticket-1',
      'registration_id': 'registration-1',
      'qr_nonce': 'nonce-123456',
      'issued_at': '2026-04-01T09:00:00.000Z',
      'status': 'issued',
    });

    final service = QrAttendanceService(
      database,
      now: () => DateTime.utc(2026, 5, 1, 10, 30),
    );
    final preview = await service.preview(
      rawValue: 'nonce-123456',
      sessionId: 'session-1',
      actor: organizer,
    );
    expect(preview.userName, 'مستخدم اختبار');
    expect(preview.eventTitle, 'فعالية اختبارية');
    expect(preview.sessionTitle, 'جلسة اختبار');
    expect(preview.ticketId, 'ticket-1');
    expect(await database.query(DatabaseConstants.attendance), isEmpty);

    final result = await service.checkIn(
      rawValue: 'nonce-123456',
      sessionId: 'session-1',
      actor: organizer,
    );
    expect(result.userName, 'مستخدم اختبار');
    expect(result.eventId, 'event-1');
    expect(await database.query(DatabaseConstants.attendance), hasLength(1));
    await expectLater(
      service.checkIn(
        rawValue: 'nonce-123456',
        sessionId: 'session-1',
        actor: organizer,
      ),
      throwsA(isA<QrAttendanceFailure>()),
    );
    await expectLater(
      service.checkIn(
        rawValue: 'nonce-123456',
        sessionId: 'session-1',
        actor: participant,
      ),
      throwsA(isA<QrAttendanceFailure>()),
    );
    expect(await database.query(DatabaseConstants.attendance), hasLength(1));
  });

  test('يرفض التذكرة في فعالية أخرى أو منتهية أو غير نشطة', () async {
    final database = await openTestDatabase();
    await database.insert(
      DatabaseConstants.users,
      userValues(id: organizer.id, role: 'organizer'),
    );
    await database.insert(
      DatabaseConstants.users,
      userValues(id: participant.id),
    );
    await database.insert(
      DatabaseConstants.events,
      eventValues(id: 'event-1', organizerId: organizer.id),
    );
    await database.insert(
      DatabaseConstants.events,
      eventValues(id: 'event-2', organizerId: organizer.id),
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
      'user_id': participant.id,
      'created_at': '2026-04-01T09:00:00.000Z',
    });
    await database.insert(DatabaseConstants.tickets, {
      'id': 'ticket-1',
      'registration_id': 'registration-1',
      'qr_nonce': 'nonce-123456',
      'issued_at': '2026-04-01T09:00:00.000Z',
      'status': 'issued',
    });

    final service = QrAttendanceService(
      database,
      now: () => DateTime.utc(2026, 5, 1, 10, 30),
    );
    await expectLater(
      service.checkIn(
        rawValue: 'nonce-123456',
        sessionId: 'session-2',
        actor: organizer,
      ),
      throwsA(isA<QrAttendanceFailure>()),
    );

    await database.update(
      DatabaseConstants.events,
      {'qr_enabled': 0},
      where: 'id = ?',
      whereArgs: ['event-1'],
    );
    await database.insert(DatabaseConstants.sessions, {
      'id': 'session-1-qr-disabled',
      'event_id': 'event-1',
      'title': 'جلسة QR متوقف',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    await expectLater(
      service.checkIn(
        rawValue: 'nonce-123456',
        sessionId: 'session-1-qr-disabled',
        actor: organizer,
      ),
      throwsA(isA<QrAttendanceFailure>()),
    );
    await database.update(
      DatabaseConstants.events,
      {'qr_enabled': 1},
      where: 'id = ?',
      whereArgs: ['event-1'],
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
        actor: organizer,
      ),
      throwsA(isA<QrAttendanceFailure>()),
    );

    await database.update(
      DatabaseConstants.events,
      {'status': 'draft'},
      where: 'id = ?',
      whereArgs: ['event-1'],
    );
    await expectLater(
      service.checkIn(
        rawValue: 'nonce-123456',
        sessionId: 'session-1',
        actor: organizer,
      ),
      throwsA(isA<QrAttendanceFailure>()),
    );

    await database.update(
      DatabaseConstants.events,
      {'status': 'active', 'ends_at': '2026-05-01T10:00:00.000Z'},
      where: 'id = ?',
      whereArgs: ['event-1'],
    );
    await expectLater(
      service.preview(
        rawValue: 'nonce-123456',
        sessionId: 'session-1',
        actor: organizer,
      ),
      throwsA(
        isA<QrAttendanceFailure>().having(
          (failure) => failure.message,
          'message',
          'انتهت صلاحية التذكرة لهذه الفعالية.',
        ),
      ),
    );
    await expectLater(
      service.checkIn(
        rawValue: 'nonce-123456',
        sessionId: 'session-1',
        actor: organizer,
      ),
      throwsA(isA<QrAttendanceFailure>()),
    );
    expect(await database.query(DatabaseConstants.attendance), isEmpty);
  });

  test('يرفض معاينة وحضور الجلسة قبل بدايتها أو بعد انتهائها', () async {
    final database = await openTestDatabase();
    await database.insert(
      DatabaseConstants.users,
      userValues(id: organizer.id, role: organizer.role),
    );
    await database.insert(
      DatabaseConstants.users,
      userValues(id: participant.id),
    );
    await database.insert(
      DatabaseConstants.events,
      eventValues(id: 'event-window', organizerId: organizer.id),
    );
    await database.insert(DatabaseConstants.sessions, {
      'id': 'session-window',
      'event_id': 'event-window',
      'title': 'جلسة بوقت محدد',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    await database.insert(DatabaseConstants.registrations, {
      'id': 'registration-window',
      'event_id': 'event-window',
      'user_id': participant.id,
      'created_at': '2026-04-01T09:00:00.000Z',
    });
    await database.insert(DatabaseConstants.tickets, {
      'id': 'ticket-window',
      'registration_id': 'registration-window',
      'qr_nonce': 'nonce-window',
      'issued_at': '2026-04-01T09:00:00.000Z',
      'status': 'issued',
    });

    final before = QrAttendanceService(
      database,
      now: () => DateTime.utc(2026, 5, 1, 9, 30),
    );
    final preview = await before.preview(
      rawValue: 'nonce-window',
      sessionId: 'session-window',
      actor: organizer,
    );
    expect(preview.ticketId, 'ticket-window');
    await expectLater(
      before.checkIn(
        rawValue: 'nonce-window',
        sessionId: 'session-window',
        actor: organizer,
      ),
      throwsA(
        isA<QrAttendanceFailure>().having(
          (failure) => failure.message,
          'message',
          'لا يمكن تسجيل الحضور قبل بدء الجلسة.',
        ),
      ),
    );

    final after = QrAttendanceService(
      database,
      now: () => DateTime.utc(2026, 5, 1, 11, 1),
    );
    await expectLater(
      after.checkIn(
        rawValue: 'nonce-window',
        sessionId: 'session-window',
        actor: organizer,
      ),
      throwsA(
        isA<QrAttendanceFailure>().having(
          (failure) => failure.message,
          'message',
          'انتهت صلاحية تسجيل الحضور لهذه الجلسة.',
        ),
      ),
    );
    expect(await database.query(DatabaseConstants.attendance), isEmpty);
  });

  test('يسمح للمدير بتسجيل الحضور في فعالية يملكها منظم', () async {
    final database = await openTestDatabase();
    final admin = User(
      id: 'admin-1',
      name: 'مدير',
      email: 'admin@example.test',
      role: 'admin',
      createdAt: DateTime.utc(2026),
    );
    await database.insert(
      DatabaseConstants.users,
      userValues(id: organizer.id, role: organizer.role),
    );
    await database.insert(
      DatabaseConstants.users,
      userValues(id: admin.id, role: admin.role),
    );
    await database.insert(
      DatabaseConstants.users,
      userValues(id: participant.id),
    );
    await database.insert(
      DatabaseConstants.events,
      eventValues(id: 'event-admin-checkin', organizerId: organizer.id),
    );
    await database.insert(DatabaseConstants.sessions, {
      'id': 'session-admin-checkin',
      'event_id': 'event-admin-checkin',
      'title': 'جلسة اختبار',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    await database.insert(DatabaseConstants.registrations, {
      'id': 'registration-admin-checkin',
      'event_id': 'event-admin-checkin',
      'user_id': participant.id,
      'created_at': '2026-04-01T09:00:00.000Z',
    });
    await database.insert(DatabaseConstants.tickets, {
      'id': 'ticket-admin-checkin',
      'registration_id': 'registration-admin-checkin',
      'qr_nonce': 'nonce-admin-checkin',
      'issued_at': '2026-04-01T09:00:00.000Z',
      'status': 'issued',
    });

    final service = QrAttendanceService(
      database,
      now: () => DateTime.utc(2026, 5, 1, 10, 30),
    );
    final preview = await service.preview(
      rawValue: 'nonce-admin-checkin',
      sessionId: 'session-admin-checkin',
      actor: admin,
    );
    expect(preview.eventId, 'event-admin-checkin');
    await service.checkIn(
      rawValue: 'nonce-admin-checkin',
      sessionId: 'session-admin-checkin',
      actor: admin,
    );
    expect(await database.query(DatabaseConstants.attendance), hasLength(1));
  });
}
