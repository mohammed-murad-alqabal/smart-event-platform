import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/database/database_constants.dart';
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
    final registration = RegistrationModel(id: 'registration-1', eventId: 'event-1', userId: 'user-1', createdAt: DateTime.utc(2026, 4, 1));
    await registrationRepository.save(registration);
    expect((await registrationRepository.findForUser('event-1', 'user-1'))?.id, 'registration-1');

    final ticketRepository = TicketRepositoryImpl(database);
    final ticket = TicketModel(id: 'ticket-1', registrationId: registration.id, qrNonce: 'nonce-1', issuedAt: DateTime.utc(2026, 4, 1), status: 'issued');
    await ticketRepository.save(ticket);
    expect((await ticketRepository.findByQrNonce('nonce-1'))?.registrationId, registration.id);

    await database.insert(DatabaseConstants.sessions, {'id': 'session-1', 'event_id': 'event-1', 'title': 'جلسة', 'description': '', 'starts_at': '2026-05-01T10:00:00.000Z', 'ends_at': '2026-05-01T11:00:00.000Z'});
    final attendanceRepository = AttendanceRepositoryImpl(database);
    final attendance = AttendanceModel(id: 'attendance-1', ticketId: ticket.id, sessionId: 'session-1', checkedInAt: DateTime.utc(2026, 5, 1, 10, 5));
    await attendanceRepository.checkIn(attendance);
    await attendanceRepository.checkIn(AttendanceModel(id: 'attendance-2', ticketId: ticket.id, sessionId: 'session-1', checkedInAt: DateTime.utc(2026, 5, 1, 10, 6)));

    expect((await attendanceRepository.listBySession('session-1')), hasLength(1));
    expect((await attendanceRepository.findForTicket(ticket.id, 'session-1'))?.id, 'attendance-1');
  });
}
