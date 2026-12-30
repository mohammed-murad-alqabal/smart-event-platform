import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/app/local_app_data.dart';
import '../../../lib/features/attendance/data/repositories/attendance_repository_impl.dart';
import '../../../lib/features/attendance/data/models/attendance_model.dart';
import '../../../lib/features/events/data/repositories/registration_repository_impl.dart';
import '../../../lib/features/events/data/models/registration_model.dart';
import '../../../lib/features/tickets/data/repositories/ticket_repository_impl.dart';
import '../../../lib/features/tickets/data/models/ticket_model.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('يحفظ التسجيل والتذكرة والحضور ثم يسترجعها محلياً', () async {
    final database = await openTestDatabase();
    await database.insert(DatabaseConstants.users, userValues());
    await database.insert(DatabaseConstants.events, eventValues());

    final registrationRepository = RegistrationRepositoryImpl(database);
    final registration = RegistrationModel(
      id: 'registration-1',
      eventId: 'event-1',
      userId: 'user-1',
      createdAt: DateTime.utc(2026, 4, 1),
    );
    await registrationRepository.save(registration);
    expect(
      (await registrationRepository.findForUser('event-1', 'user-1'))?.id,
      'registration-1',
    );

    final ticketRepository = TicketRepositoryImpl(database);
    final ticket = TicketModel(
      id: 'ticket-1',
      registrationId: registration.id,
      qrNonce: 'nonce-1',
      issuedAt: DateTime.utc(2026, 4, 1),
      status: 'issued',
    );
    await ticketRepository.save(ticket);
    expect(
      (await ticketRepository.findByQrNonce('nonce-1'))?.registrationId,
      registration.id,
    );

    await database.insert(DatabaseConstants.sessions, {
      'id': 'session-1',
      'event_id': 'event-1',
      'title': 'جلسة',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    final attendanceRepository = AttendanceRepositoryImpl(database);
    final attendance = AttendanceModel(
      id: 'attendance-1',
      ticketId: ticket.id,
      sessionId: 'session-1',
      checkedInAt: DateTime.utc(2026, 5, 1, 10, 5),
    );
    await attendanceRepository.checkIn(attendance);
    await attendanceRepository.checkIn(
      AttendanceModel(
        id: 'attendance-2',
        ticketId: ticket.id,
        sessionId: 'session-1',
        checkedInAt: DateTime.utc(2026, 5, 1, 10, 6),
      ),
    );

    expect(
      (await attendanceRepository.listBySession('session-1')),
      hasLength(1),
    );
    expect(
      (await attendanceRepository.findForTicket(ticket.id, 'session-1'))?.id,
      'attendance-1',
    );
    final appData = LocalAppData.testing(database);
    final history = await appData.currentAttendance('user-1');
    expect(history, hasLength(1));
    expect(history.single.sessionTitle, 'جلسة');
  });

  test(
    'يرفض مستودع التسجيل مستخدماً غير موجود أو تكراراً أو سعة ممتلئة',
    () async {
      final database = await openTestDatabase();
      await database.insert(DatabaseConstants.users, userValues(id: 'user-1'));
      await database.insert(DatabaseConstants.users, userValues(id: 'user-2'));
      await database.insert(DatabaseConstants.events, {
        ...eventValues(),
        'capacity': 1,
      });
      final repository = RegistrationRepositoryImpl(database);

      await repository.save(
        RegistrationModel(
          id: 'registration-1',
          eventId: 'event-1',
          userId: 'user-1',
          createdAt: DateTime.utc(2026, 4, 1),
        ),
      );

      await expectLater(
        repository.save(
          RegistrationModel(
            id: 'registration-duplicate',
            eventId: 'event-1',
            userId: 'user-1',
            createdAt: DateTime.utc(2026, 4, 2),
          ),
        ),
        throwsA(isA<RegistrationRepositoryFailure>()),
      );
      await expectLater(
        repository.save(
          RegistrationModel(
            id: 'registration-missing',
            eventId: 'event-1',
            userId: 'missing-user',
            createdAt: DateTime.utc(2026, 4, 2),
          ),
        ),
        throwsA(isA<RegistrationRepositoryFailure>()),
      );

      final ticketRepository = TicketRepositoryImpl(database);
      await ticketRepository.save(
        TicketModel(
          id: 'ticket-1',
          registrationId: 'registration-1',
          qrNonce: 'nonce-1',
          issuedAt: DateTime.utc(2026, 4, 1),
          status: 'issued',
        ),
      );
      await ticketRepository.markCancelled('ticket-1');

      await repository.save(
        RegistrationModel(
          id: 'registration-2',
          eventId: 'event-1',
          userId: 'user-2',
          createdAt: DateTime.utc(2026, 4, 2),
        ),
      );

      await expectLater(
        repository.save(
          RegistrationModel(
            id: 'registration-duplicate-capacity',
            eventId: 'event-1',
            userId: 'missing-user',
            createdAt: DateTime.utc(2026, 4, 2),
          ),
        ),
        throwsA(isA<RegistrationRepositoryFailure>()),
      );
    },
  );

  test('يفرض السعة ويدعم إلغاء التسجيل وإعادة إصدار التذكرة', () async {
    final database = await openTestDatabase();
    await database.insert(DatabaseConstants.users, userValues(id: 'user-1'));
    await database.insert(DatabaseConstants.users, userValues(id: 'user-2'));
    await database.insert(DatabaseConstants.events, {
      ...eventValues(id: 'event-1'),
      'starts_at': '2027-05-01T09:00:00.000Z',
      'ends_at': '2027-05-01T17:00:00.000Z',
      'registration_closes_at': '2027-04-30T23:59:00.000Z',
      'capacity': 1,
    });
    final data = LocalAppData.testing(database);
    final firstTicket = await data.registerForEvent(
      eventId: 'event-1',
      userId: 'user-1',
    );
    await expectLater(
      data.registerForEvent(eventId: 'event-1', userId: 'user-2'),
      throwsA(isA<StateError>()),
    );
    await data.cancelRegistration(eventId: 'event-1', userId: 'user-1');
    expect(
      (await data.tickets.findByRegistration(firstTicket.registrationId))
          ?.status,
      'cancelled',
    );
    final reissued = await data.registerForEvent(
      eventId: 'event-1',
      userId: 'user-1',
    );
    expect(reissued.status, 'issued');
    expect(reissued.id, firstTicket.id);
  });

  test('يرفض التسجيل الجديد عند إيقاف التسجيل العام', () async {
    final database = await openTestDatabase();
    await database.insert(DatabaseConstants.users, userValues(id: 'user-1'));
    await database.insert(DatabaseConstants.events, {
      ...eventValues(id: 'event-public-off'),
      'starts_at': '2027-05-01T09:00:00.000Z',
      'ends_at': '2027-05-01T17:00:00.000Z',
      'public_registration_enabled': 0,
    });
    final data = LocalAppData.testing(database);

    await expectLater(
      data.registerForEvent(eventId: 'event-public-off', userId: 'user-1'),
      throwsA(isA<StateError>()),
    );
    expect(
      await database.query(
        DatabaseConstants.registrations,
        where: 'event_id = ?',
        whereArgs: ['event-public-off'],
      ),
      isEmpty,
    );
  });

  test('يرفض إلغاء تسجيل تذكرة استخدمت للحضور', () async {
    final database = await openTestDatabase();
    await database.insert(DatabaseConstants.users, userValues(id: 'user-1'));
    await database.insert(DatabaseConstants.events, {
      ...eventValues(id: 'event-1'),
      'starts_at': '2027-05-01T09:00:00.000Z',
      'ends_at': '2027-05-01T17:00:00.000Z',
      'registration_closes_at': '2027-04-30T23:59:00.000Z',
    });
    await database.insert(DatabaseConstants.sessions, {
      'id': 'session-1',
      'event_id': 'event-1',
      'title': 'جلسة',
      'description': '',
      'starts_at': '2027-05-01T10:00:00.000Z',
      'ends_at': '2027-05-01T11:00:00.000Z',
    });
    final data = LocalAppData.testing(database);
    final ticket = await data.registerForEvent(
      eventId: 'event-1',
      userId: 'user-1',
    );
    await database.insert(DatabaseConstants.attendance, {
      'id': 'attendance-1',
      'ticket_id': ticket.id,
      'session_id': 'session-1',
      'checked_in_at': '2027-05-01T10:05:00.000Z',
    });
    await expectLater(
      data.cancelRegistration(eventId: 'event-1', userId: 'user-1'),
      throwsA(isA<StateError>()),
    );
  });

  test('لا يسمح مستودع التذكرة بانتقال حالة عكسي أو nonce فارغ', () async {
    final database = await openTestDatabase();
    await database.insert(DatabaseConstants.users, userValues(id: 'user-1'));
    await database.insert(DatabaseConstants.events, eventValues());
    await database.insert(
      DatabaseConstants.registrations,
      registrationValues(eventId: 'event-1', userId: 'user-1'),
    );
    final repository = TicketRepositoryImpl(database);

    expect(
      () => repository.save(
        TicketModel(
          id: 'ticket-empty',
          registrationId: 'registration-1',
          qrNonce: '',
          issuedAt: DateTime.utc(2026, 4, 1),
          status: 'issued',
        ),
      ),
      throwsA(isA<TicketRepositoryFailure>()),
    );

    await repository.save(
      TicketModel(
        id: 'ticket-1',
        registrationId: 'registration-1',
        qrNonce: 'nonce-1',
        issuedAt: DateTime.utc(2026, 4, 1),
        status: 'issued',
      ),
    );
    await repository.markUsed('ticket-1');
    expect(
      () => repository.markCancelled('ticket-1'),
      throwsA(isA<TicketRepositoryFailure>()),
    );
  });
}
