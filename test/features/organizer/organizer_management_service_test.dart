import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/sync/sync_operation.dart';
import '../../../lib/core/sync/sync_queue_repository.dart';
import '../../../lib/features/auth/domain/entities/user.dart';
import '../../../lib/features/events/data/models/event_model.dart';
import '../../../lib/features/events/domain/entities/event.dart';
import '../../../lib/features/organizer/domain/organizer_management_service.dart';
import '../../../lib/features/organizer/domain/organizer_report_service.dart';
import '../../../lib/features/program/domain/entities/session.dart';
import '../../../lib/features/program/domain/entities/room.dart';
import '../../../lib/features/program/domain/entities/speaker.dart';
import '../../helpers/database_test_support.dart';

void main() {
  final organizer = User(
    id: 'organizer-1',
    name: 'منظم',
    email: 'organizer-1@example.test',
    role: 'organizer',
    createdAt: DateTime.utc(2026, 1, 1),
  );
  final participant = User(
    id: 'participant-1',
    name: 'مشارك',
    email: 'participant-1@example.test',
    role: 'participant',
    createdAt: DateTime.utc(2026, 1, 1),
  );

  Future<OrganizerManagementService> openService() async {
    final database = await openTestDatabase();
    await database.insert(
      'users',
      userValues(id: organizer.id, role: organizer.role),
    );
    await database.insert('users', userValues(id: participant.id));
    return OrganizerManagementService(database);
  }

  Event event({
    String id = 'event-owned',
    String organizerId = 'organizer-1',
  }) => EventModel(
    id: id,
    organizerId: organizerId,
    title: 'فعالية المنظم',
    description: 'وصف',
    startsAt: DateTime.utc(2026, 5, 1, 9),
    endsAt: DateTime.utc(2026, 5, 1, 17),
    registrationClosesAt: DateTime.utc(2026, 4, 30, 23),
    location: 'قاعة الاختبار',
    capacity: 100,
    status: 'draft',
    createdAt: DateTime.utc(2026, 1, 1),
  );

  test('ينشئ ويعدل ويحذف المنظم فعاليته فقط', () async {
    final service = await openService();
    await service.createEvent(actor: organizer, event: event());
    expect((await service.listEvents(organizer)).single.title, 'فعالية المنظم');

    final updated = event().copyWithTitle('فعالية محدثة');
    await service.updateEvent(actor: organizer, event: updated);
    expect((await service.listEvents(organizer)).single.title, 'فعالية محدثة');

    await service.deleteEvent(actor: organizer, eventId: updated.id);
    expect(await service.listEvents(organizer), isEmpty);

    final pending = await SyncQueueRepository(service.database)
        .pending(ownerUid: organizer.id);
    final eventOperations = pending
        .where((operation) => operation.entityType == 'event')
        .map((operation) => operation.operation)
        .toSet();
    expect(eventOperations, {
      SyncOperationType.create,
      SyncOperationType.update,
      SyncOperationType.delete,
    });
  });

  test('يرفض المشارك ومالك آخر الوصول إلى فعالية المنظم', () async {
    final service = await openService();
    await service.createEvent(actor: organizer, event: event());

    expect(
      () => service.listEvents(participant),
      throwsA(isA<OrganizerCrudFailure>()),
    );
    expect(
      () => service.updateEvent(
        actor: organizer,
        event: event(organizerId: 'participant-1'),
      ),
      throwsA(isA<OrganizerCrudFailure>()),
    );
  });

  test('يتحقق من وقوع الجلسة داخل فترة الفعالية', () async {
    final service = await openService();
    await service.createEvent(actor: organizer, event: event());

    final invalid = Session(
      id: 'session-invalid',
      eventId: 'event-owned',
      title: 'جلسة خارجية',
      description: '',
      startsAt: DateTime.utc(2026, 4, 30, 9),
      endsAt: DateTime.utc(2026, 4, 30, 10),
    );
    expect(
      () => service.createSession(actor: organizer, session: invalid),
      throwsA(isA<OrganizerCrudFailure>()),
    );
  });

  test('ينشئ ويعدل ويحذف جلسة ضمن فعالية مملوكة', () async {
    final service = await openService();
    await service.createEvent(actor: organizer, event: event());
    final session = Session(
      id: 'session-owned',
      eventId: 'event-owned',
      title: 'الجلسة الافتتاحية',
      description: 'وصف الجلسة',
      startsAt: DateTime.utc(2026, 5, 1, 10),
      endsAt: DateTime.utc(2026, 5, 1, 11),
      maxAttendees: 80,
    );
    await service.createSession(actor: organizer, session: session);
    expect(
      (await service.listSessions(
        actor: organizer,
        eventId: event().id,
      )).single.title,
      'الجلسة الافتتاحية',
    );

    final updated = Session(
      id: session.id,
      eventId: session.eventId,
      title: 'جلسة محدثة',
      description: session.description,
      startsAt: session.startsAt,
      endsAt: session.endsAt,
      maxAttendees: session.maxAttendees,
    );
    await service.updateSession(actor: organizer, session: updated);
    expect(
      (await service.listSessions(
        actor: organizer,
        eventId: event().id,
      )).single.title,
      'جلسة محدثة',
    );

    await service.deleteSession(actor: organizer, sessionId: session.id);
    expect(
      await service.listSessions(actor: organizer, eventId: event().id),
      isEmpty,
    );
  });

  test('يدير القاعات والمتحدثين ويتحقق من تبعيتهما للفعالية', () async {
    final service = await openService();
    await service.createEvent(actor: organizer, event: event());
    final room = Room(
      id: 'room-owned',
      eventId: 'event-owned',
      name: 'القاعة الرئيسية',
      capacity: 100,
    );
    final speaker = Speaker(
      id: 'speaker-owned',
      eventId: 'event-owned',
      name: 'متحدث الاختبار',
      bio: 'نبذة',
    );
    await service.createRoom(actor: organizer, room: room);
    await service.createSpeaker(actor: organizer, speaker: speaker);
    expect(
      (await service.listRooms(
        actor: organizer,
        eventId: 'event-owned',
      )).single.name,
      'القاعة الرئيسية',
    );
    expect(
      (await service.listSpeakers(
        actor: organizer,
        eventId: 'event-owned',
      )).single.name,
      'متحدث الاختبار',
    );

    final session = Session(
      id: 'session-with-resources',
      eventId: 'event-owned',
      roomId: room.id,
      speakerId: speaker.id,
      title: 'جلسة مرتبطة',
      description: '',
      startsAt: DateTime.utc(2026, 5, 1, 10),
      endsAt: DateTime.utc(2026, 5, 1, 11),
    );
    await service.createSession(actor: organizer, session: session);
    expect(
      (await service.listSessions(
        actor: organizer,
        eventId: 'event-owned',
      )).single.roomId,
      room.id,
    );

    await service.deleteRoom(actor: organizer, roomId: room.id);
    await service.deleteSpeaker(actor: organizer, speakerId: speaker.id);
    expect(
      await service.listRooms(actor: organizer, eventId: 'event-owned'),
      isEmpty,
    );
    expect(
      await service.listSpeakers(actor: organizer, eventId: 'event-owned'),
      isEmpty,
    );
  });

  test('يعرض مشاركي فعاليات المنظم مع حالة التذكرة والحضور فقط', () async {
    final database = await openTestDatabase();
    await database.insert(
      'users',
      userValues(id: organizer.id, role: organizer.role),
    );
    await database.insert('users', userValues(id: participant.id));
    await database.insert(
      'events',
      eventValues(id: 'event-owned', organizerId: organizer.id),
    );
    await database.insert('sessions', {
      'id': 'session-attendee',
      'event_id': 'event-owned',
      'title': 'جلسة',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    await database.insert('registrations', {
      'id': 'registration-attendee',
      'event_id': 'event-owned',
      'user_id': participant.id,
      'created_at': '2026-04-01T09:00:00.000Z',
    });
    await database.insert('tickets', {
      'id': 'ticket-attendee',
      'registration_id': 'registration-attendee',
      'qr_nonce': 'nonce-attendee',
      'issued_at': '2026-04-01T09:00:00.000Z',
      'status': 'issued',
    });
    await database.insert('attendance', {
      'id': 'attendance-attendee',
      'ticket_id': 'ticket-attendee',
      'session_id': 'session-attendee',
      'checked_in_at': '2026-05-01T10:05:00.000Z',
    });

    final service = OrganizerManagementService(database);
    final attendees = await service.listAttendees(actor: organizer);
    expect(attendees, hasLength(1));
    expect(attendees.single.name, 'مستخدم اختبار');
    expect(attendees.single.ticketStatus, 'issued');
    expect(attendees.single.hasAttended, isTrue);
    final log = await service.listAttendanceLog(
      actor: organizer,
      eventId: 'event-owned',
    );
    expect(log, hasLength(1));
    expect(log.single.sessionTitle, 'جلسة');
    expect(
      () => service.listAttendees(actor: organizer, eventId: 'event-other'),
      throwsA(isA<OrganizerCrudFailure>()),
    );
  });

  test('ينشئ تقرير الفعالية ويهّرب قيم CSV ويمنع فعالية غير مملوكة', () async {
    final database = await openTestDatabase();
    await database.insert(
      'users',
      userValues(id: organizer.id, role: organizer.role),
    );
    await database.insert(
      'events',
      eventValues(id: 'event-owned', organizerId: organizer.id),
    );
    final service = OrganizerManagementService(database);
    final reports = OrganizerReportService(service);
    final report = await reports.eventReport(
      actor: organizer,
      eventId: 'event-owned',
    );
    expect(report.registrationCount, 0);
    expect(report.sessionCount, 0);
    expect(report.summaryCsv(), contains('"attendance_rate","0.0000"'));

    final csv = const OrganizerEventReport(
      eventId: 'event-owned',
      eventTitle: 'فعالية، تجريبية',
      sessionCount: 1,
      registrationCount: 1,
      attendedParticipantCount: 1,
      attendanceCheckInCount: 1,
      attendees: [],
    ).summaryCsv();
    expect(csv, contains('"event_title","فعالية، تجريبية"'));
    expect(
      () => reports.eventReport(actor: organizer, eventId: 'event-other'),
      throwsA(isA<OrganizerCrudFailure>()),
    );
  });

  test('ينشئ ملخص التشغيل ويحدد الفعاليات القريبة من السعة', () async {
    final database = await openTestDatabase();
    await database.insert(
      'users',
      userValues(id: organizer.id, role: organizer.role),
    );
    await database.insert('users', userValues(id: participant.id));
    await database.insert('events', {
      ...eventValues(id: 'event-owned', organizerId: organizer.id),
      'starts_at': '2026-06-01T10:00:00.000Z',
      'capacity': 5,
    });
    await database.insert('registrations', {
      'id': 'registration-ops',
      'event_id': 'event-owned',
      'user_id': participant.id,
      'created_at': '2026-04-01T09:00:00.000Z',
    });
    final service = OrganizerReportService(
      OrganizerManagementService(database),
    );
    final summary = await service.operationalSummary(
      actor: organizer,
      now: DateTime.utc(2026, 4, 1),
    );
    expect(summary.totalEvents, 1);
    expect(summary.totalRegistrations, 1);
    expect(summary.upcomingEvents, hasLength(1));
    expect(summary.lowCapacityEvents, hasLength(1));
  });
}

extension on Event {
  Event copyWithTitle(String value) => Event(
    id: id,
    organizerId: organizerId,
    title: value,
    description: description,
    startsAt: startsAt,
    endsAt: endsAt,
    registrationClosesAt: registrationClosesAt,
    location: location,
    latitude: latitude,
    longitude: longitude,
    capacity: capacity,
    status: status,
    createdAt: createdAt,
  );
}
