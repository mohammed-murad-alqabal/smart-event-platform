import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/database/database_constants.dart';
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
    int capacity = 100,
    DateTime? startsAt,
    DateTime? endsAt,
  }) => EventModel(
    id: id,
    organizerId: organizerId,
    title: 'فعالية المنظم',
    description: 'وصف',
    startsAt: startsAt ?? DateTime.utc(2026, 5, 1, 9),
    endsAt: endsAt ?? DateTime.utc(2026, 5, 1, 17),
    registrationClosesAt: DateTime.utc(2026, 4, 30, 23),
    location: 'قاعة الاختبار',
    capacity: capacity,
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
  });

  test('يحفظ metadata للفعالية ويرفض إحداثيات GPS غير الصحيحة', () async {
    final service = await openService();
    final detailedEvent = event().copyWith(
      organizingEntity: 'جامعة التقنية',
      purpose: 'تعزيز الابتكار',
      objectives: const ['تبادل المعرفة', 'بناء الشراكات'],
      targetAudience: 'الطلاب والباحثون',
      tracks: const ['الذكاء الاصطناعي'],
      country: 'السعودية',
      city: 'الرياض',
      latitude: 24.7136,
      longitude: 46.6753,
    );
    await service.createEvent(actor: organizer, event: detailedEvent);

    final saved = (await service.listEvents(organizer)).single;
    expect(saved.organizingEntity, 'جامعة التقنية');
    expect(saved.purpose, 'تعزيز الابتكار');
    expect(saved.objectives, ['تبادل المعرفة', 'بناء الشراكات']);
    expect(saved.targetAudience, 'الطلاب والباحثون');
    expect(saved.tracks, ['الذكاء الاصطناعي']);
    expect(saved.country, 'السعودية');
    expect(saved.city, 'الرياض');
    expect(saved.latitude, 24.7136);
    expect(saved.longitude, 46.6753);

    await expectLater(
      service.updateEvent(
        actor: organizer,
        event: detailedEvent.copyWith(latitude: 91),
      ),
      throwsA(isA<OrganizerCrudFailure>()),
    );
    await expectLater(
      service.updateEvent(
        actor: organizer,
        event: detailedEvent
            .copyWith(clearCoordinates: true)
            .copyWith(latitude: 24),
      ),
      throwsA(isA<OrganizerCrudFailure>()),
    );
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

  test('يرفض ممثلاً للمنظم غير موجود أو دوره غير صالح في SQLite', () async {
    final database = await openTestDatabase();
    await database.insert(
      'users',
      userValues(id: 'participant-forged', role: 'participant'),
    );
    final service = OrganizerManagementService(database);
    final forgedOrganizer = User(
      id: 'participant-forged',
      name: 'دور مزيف',
      email: 'participant-forged@example.test',
      role: 'organizer',
      createdAt: DateTime.utc(2026, 1, 1),
    );

    await expectLater(
      service.createEvent(
        actor: forgedOrganizer,
        event: event(organizerId: forgedOrganizer.id),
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

  test('يحافظ على الجلسة إذا كانت لها سجلات حضور أو تقييمات', () async {
    final database = await openTestDatabase();
    await database.insert(
      DatabaseConstants.users,
      userValues(id: organizer.id, role: organizer.role),
    );
    await database.insert(
      DatabaseConstants.users,
      userValues(id: participant.id),
    );
    final service = OrganizerManagementService(database);
    await service.createEvent(actor: organizer, event: event());
    final session = Session(
      id: 'session-with-history',
      eventId: 'event-owned',
      title: 'جلسة ذات سجل',
      description: '',
      startsAt: DateTime.utc(2026, 5, 1, 10),
      endsAt: DateTime.utc(2026, 5, 1, 11),
    );
    await service.createSession(actor: organizer, session: session);
    await database.insert(
      DatabaseConstants.registrations,
      registrationValues(
        id: 'registration-history',
        eventId: event().id,
        userId: participant.id,
      ),
    );
    await database.insert(DatabaseConstants.tickets, {
      'id': 'ticket-history',
      'registration_id': 'registration-history',
      'qr_nonce': 'nonce-history',
      'issued_at': '2026-04-01T09:00:00.000Z',
      'status': 'used',
    });
    await database.insert(DatabaseConstants.attendance, {
      'id': 'attendance-history',
      'ticket_id': 'ticket-history',
      'session_id': session.id,
      'checked_in_at': '2026-05-01T10:05:00.000Z',
    });

    await expectLater(
      service.deleteSession(actor: organizer, sessionId: session.id),
      throwsA(isA<OrganizerCrudFailure>()),
    );
    expect(
      await database.findById(DatabaseConstants.sessions, session.id),
      isNotNull,
    );
    expect(
      await database.findById(
        DatabaseConstants.attendance,
        'attendance-history',
      ),
      isNotNull,
    );

    await database.delete(
      DatabaseConstants.attendance,
      where: 'id = ?',
      whereArgs: const ['attendance-history'],
    );
    await database.insert(DatabaseConstants.sessionRatings, {
      'id': 'rating-history',
      'user_id': participant.id,
      'session_id': session.id,
      'stars': 5,
      'rated_at': '2026-05-02T09:00:00.000Z',
    });

    await expectLater(
      service.deleteSession(actor: organizer, sessionId: session.id),
      throwsA(isA<OrganizerCrudFailure>()),
    );
    expect(
      await database.findById(DatabaseConstants.sessions, session.id),
      isNotNull,
    );
    expect(
      await database.findById(
        DatabaseConstants.sessionRatings,
        'rating-history',
      ),
      isNotNull,
    );
  });

  test('يرفض تعديل الفعالية بما يبطل جلسة موجودة', () async {
    final service = await openService();
    await service.createEvent(actor: organizer, event: event());
    await service.createSession(
      actor: organizer,
      session: Session(
        id: 'session-existing',
        eventId: 'event-owned',
        title: 'جلسة قائمة',
        description: '',
        startsAt: DateTime.utc(2026, 5, 1, 10),
        endsAt: DateTime.utc(2026, 5, 1, 11),
        maxAttendees: 80,
      ),
    );

    await expectLater(
      service.updateEvent(actor: organizer, event: event(capacity: 79)),
      throwsA(isA<OrganizerCrudFailure>()),
    );
    await expectLater(
      service.updateEvent(
        actor: organizer,
        event: event(endsAt: DateTime.utc(2026, 5, 1, 10, 30)),
      ),
      throwsA(isA<OrganizerCrudFailure>()),
    );
    final unchanged = (await service.listEvents(organizer)).single;
    expect(unchanged.capacity, 100);
    expect(unchanged.endsAt.hour, 17);
  });

  test('يرفض خفض سعة الفعالية عن التسجيلات النشطة دون تعديلها', () async {
    final database = await openTestDatabase();
    await database.insert(
      DatabaseConstants.users,
      userValues(id: organizer.id, role: organizer.role),
    );
    await database.insert(
      DatabaseConstants.users,
      userValues(id: 'participant-a'),
    );
    await database.insert(
      DatabaseConstants.users,
      userValues(id: 'participant-b'),
    );
    final service = OrganizerManagementService(database);
    await service.createEvent(actor: organizer, event: event(capacity: 10));

    for (final suffix in ['a', 'b']) {
      final registrationId = 'registration-$suffix';
      await database.insert(DatabaseConstants.registrations, {
        'id': registrationId,
        'event_id': 'event-owned',
        'user_id': 'participant-$suffix',
        'created_at': '2026-01-01T00:00:00.000Z',
      });
      await database.insert(DatabaseConstants.tickets, {
        'id': 'ticket-$suffix',
        'registration_id': registrationId,
        'qr_nonce': 'nonce-$suffix',
        'issued_at': '2026-01-01T00:00:00.000Z',
        'status': 'issued',
      });
    }

    await expectLater(
      service.updateEvent(actor: organizer, event: event(capacity: 1)),
      throwsA(
        isA<OrganizerCrudFailure>().having(
          (failure) => failure.message,
          'message',
          contains('التسجيلات النشطة'),
        ),
      ),
    );
    expect((await service.listEvents(organizer)).single.capacity, 10);
  });

  test('يرفض سعة جلسة أكبر من القاعة ويحمي القاعة عند خفض سعتها', () async {
    final service = await openService();
    await service.createEvent(actor: organizer, event: event());
    const room = Room(
      id: 'room-small',
      eventId: 'event-owned',
      name: 'قاعة صغيرة',
      capacity: 20,
    );
    await service.createRoom(actor: organizer, room: room);

    await expectLater(
      service.createSession(
        actor: organizer,
        session: Session(
          id: 'session-too-large',
          eventId: 'event-owned',
          roomId: room.id,
          title: 'جلسة أكبر من القاعة',
          description: '',
          startsAt: DateTime.utc(2026, 5, 1, 10),
          endsAt: DateTime.utc(2026, 5, 1, 11),
          maxAttendees: 21,
        ),
      ),
      throwsA(isA<OrganizerCrudFailure>()),
    );
    await service.createSession(
      actor: organizer,
      session: Session(
        id: 'session-fits-room',
        eventId: 'event-owned',
        roomId: room.id,
        title: 'جلسة مناسبة',
        description: '',
        startsAt: DateTime.utc(2026, 5, 1, 10),
        endsAt: DateTime.utc(2026, 5, 1, 11),
        maxAttendees: 20,
      ),
    );

    await expectLater(
      service.updateRoom(
        actor: organizer,
        room: const Room(
          id: 'room-small',
          eventId: 'event-owned',
          name: 'قاعة صغيرة',
          capacity: 19,
        ),
      ),
      throwsA(isA<OrganizerCrudFailure>()),
    );
    expect(
      (await service.listRooms(
        actor: organizer,
        eventId: event().id,
      )).single.capacity,
      20,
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

    await expectLater(
      service.deleteRoom(actor: organizer, roomId: room.id),
      throwsA(isA<OrganizerCrudFailure>()),
    );
    await expectLater(
      service.deleteSpeaker(actor: organizer, speakerId: speaker.id),
      throwsA(isA<OrganizerCrudFailure>()),
    );
    await service.deleteSession(actor: organizer, sessionId: session.id);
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
    await database.insert('users', userValues(id: 'participant-used'));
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
    await database.insert('registrations', {
      'id': 'registration-used',
      'event_id': 'event-owned',
      'user_id': 'participant-used',
      'created_at': '2026-04-02T09:00:00.000Z',
    });
    await database.insert('tickets', {
      'id': 'ticket-used',
      'registration_id': 'registration-used',
      'qr_nonce': 'nonce-used-ticket',
      'issued_at': '2026-04-02T09:00:00.000Z',
      'status': 'used',
    });
    await database.insert('attendance', {
      'id': 'attendance-attendee',
      'ticket_id': 'ticket-attendee',
      'session_id': 'session-attendee',
      'checked_in_at': '2026-05-01T10:05:00.000Z',
    });

    await database.insert(
      'events',
      eventValues(id: 'event-other', organizerId: organizer.id),
    );
    await database.insert('sessions', {
      'id': 'session-other',
      'event_id': 'event-other',
      'title': 'جلسة فعالية أخرى',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    await database.insert('attendance', {
      'id': 'attendance-other-session',
      'ticket_id': 'ticket-attendee',
      'session_id': 'session-other',
      'checked_in_at': '2026-05-01T10:06:00.000Z',
    });

    final service = OrganizerManagementService(database);
    final attendees = await service.listAttendees(actor: organizer);
    expect(attendees, hasLength(2));
    final attended = attendees.firstWhere((attendee) => attendee.hasAttended);
    expect(attended.name, 'مستخدم اختبار');
    expect(attended.ticketStatus, 'issued');
    expect(attended.attendedSessions, 1);
    final badges = await service.listIssuedBadgeRecords(
      actor: organizer,
      eventId: 'event-owned',
    );
    expect(badges, hasLength(1));
    expect(badges.single.participantName, 'مستخدم اختبار');
    expect(badges.single.ticketId, 'ticket-attendee');
    expect(badges.single.qrNonce, 'nonce-attendee');
    expect(
      await service.listIssuedBadgeRecords(
        actor: organizer,
        eventId: 'event-other',
      ),
      isEmpty,
    );
    await expectLater(
      service.listIssuedBadgeRecords(
        actor: User(
          id: 'organizer-other',
          name: 'منظم آخر',
          email: 'other@example.test',
          role: 'organizer',
          createdAt: DateTime.utc(2026, 1, 1),
        ),
        eventId: 'event-owned',
      ),
      throwsA(isA<OrganizerCrudFailure>()),
    );
    final log = await service.listAttendanceLog(
      actor: organizer,
      eventId: 'event-owned',
    );
    expect(log, hasLength(1));
    expect(log.single.sessionTitle, 'جلسة');
    expect(
      await service.listAttendees(actor: organizer, eventId: 'event-other'),
      isEmpty,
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
    final attendeeCsv = OrganizerEventReport(
      eventId: 'event-owned',
      eventTitle: 'فعالية، تجريبية',
      sessionCount: 2,
      registrationCount: 1,
      attendedParticipantCount: 1,
      attendanceCheckInCount: 2,
      attendees: [
        OrganizerAttendee(
          userId: 'user-1',
          name: 'اسم، "مقتبس"',
          email: 'person@example.test',
          eventId: 'event-owned',
          eventTitle: 'فعالية، تجريبية',
          registeredAt: DateTime.utc(2026, 4, 1),
          ticketStatus: 'issued',
          attendedSessions: 2,
        ),
      ],
    ).attendeesCsv();
    expect(attendeeCsv, contains('"report_summary","value"'));
    expect(attendeeCsv, contains('"attendance_check_ins","2"'));
    expect(
      attendeeCsv,
      contains(
        '"name","email","event","registered_at","ticket_status","attended_sessions"',
      ),
    );
    expect(attendeeCsv, contains('"اسم، ""مقتبس"""'));
    expect(
      attendeeCsv.indexOf('"report_summary","value"'),
      lessThan(attendeeCsv.indexOf('"name","email"')),
    );
    expect(
      () => reports.eventReport(actor: organizer, eventId: 'event-other'),
      throwsA(isA<OrganizerCrudFailure>()),
    );
  });

  test(
    'يجمع FR-09 ضمن الفعالية المملوكة ويطبق تعريفات الفريد والتقييمات والحالات',
    () async {
      final database = await openTestDatabase();
      for (final id in [
        organizer.id,
        'participant-1',
        'participant-2',
        'participant-3',
        'participant-4',
        'other-organizer',
        'other-participant',
      ]) {
        await database.insert(
          DatabaseConstants.users,
          userValues(
            id: id,
            role: id == organizer.id ? organizer.role : 'participant',
          ),
        );
      }
      await database.insert(
        DatabaseConstants.events,
        eventValues(id: 'event-owned', organizerId: organizer.id),
      );
      await database.insert(
        DatabaseConstants.events,
        eventValues(id: 'event-owned-2', organizerId: organizer.id),
      );
      await database.insert(
        DatabaseConstants.events,
        eventValues(id: 'event-other', organizerId: 'other-organizer'),
      );
      for (final (id, eventId, name) in [
        ('speaker-1', 'event-owned', 'متحدث أول'),
        ('speaker-2', 'event-owned', 'متحدث ثان'),
        ('speaker-other', 'event-other', 'متحدث آخر'),
      ]) {
        await database.insert(DatabaseConstants.speakers, {
          'id': id,
          'event_id': eventId,
          'name': name,
          'bio': '',
        });
      }
      for (final (id, eventId, speakerId, title, startsAt) in [
        (
          'session-1',
          'event-owned',
          'speaker-1',
          'الجلسة الأولى',
          '2026-05-01T09:00:00.000Z',
        ),
        (
          'session-2',
          'event-owned',
          'speaker-2',
          'الجلسة الثانية',
          '2026-05-01T11:00:00.000Z',
        ),
        (
          'session-3',
          'event-owned-2',
          null,
          'جلسة المحفظة الثانية',
          '2026-06-01T09:00:00.000Z',
        ),
        (
          'session-other',
          'event-other',
          'speaker-other',
          'جلسة خارج الملكية',
          '2026-05-01T09:00:00.000Z',
        ),
      ]) {
        await database.insert(DatabaseConstants.sessions, {
          'id': id,
          'event_id': eventId,
          'speaker_id': speakerId,
          'title': title,
          'description': '',
          'starts_at': startsAt,
          'ends_at': DateTime.parse(startsAt)
              .add(const Duration(hours: 1))
              .toIso8601String(),
        });
      }

      Future<void> addTicket({
        required String registrationId,
        required String eventId,
        required String userId,
        required String ticketId,
        required String status,
        String createdAt = '2026-04-01T09:00:00.000Z',
      }) async {
        await database.insert(DatabaseConstants.registrations, {
          'id': registrationId,
          'event_id': eventId,
          'user_id': userId,
          'created_at': createdAt,
        });
        await database.insert(DatabaseConstants.tickets, {
          'id': ticketId,
          'registration_id': registrationId,
          'qr_nonce': 'nonce-$ticketId',
          'issued_at': '2026-04-01T09:00:00.000Z',
          'status': status,
        });
      }

      await addTicket(
        registrationId: 'registration-1',
        eventId: 'event-owned',
        userId: 'participant-1',
        ticketId: 'ticket-1',
        status: 'used',
        createdAt: '2026-04-10T09:00:00.000Z',
      );
      await addTicket(
        registrationId: 'registration-2',
        eventId: 'event-owned',
        userId: 'participant-2',
        ticketId: 'ticket-2',
        status: 'issued',
      );
      await addTicket(
        registrationId: 'registration-3',
        eventId: 'event-owned',
        userId: 'participant-3',
        ticketId: 'ticket-3',
        status: 'expired',
      );
      await addTicket(
        registrationId: 'registration-4',
        eventId: 'event-owned',
        userId: 'participant-4',
        ticketId: 'ticket-4',
        status: 'cancelled',
      );
      await addTicket(
        registrationId: 'registration-5',
        eventId: 'event-owned-2',
        userId: 'participant-1',
        ticketId: 'ticket-5',
        status: 'used',
      );
      await addTicket(
        registrationId: 'registration-other',
        eventId: 'event-other',
        userId: 'other-participant',
        ticketId: 'ticket-other',
        status: 'used',
      );

      for (final (id, ticketId, sessionId) in [
        ('attendance-1', 'ticket-1', 'session-1'),
        ('attendance-2', 'ticket-1', 'session-2'),
        ('attendance-3', 'ticket-2', 'session-1'),
        ('attendance-4', 'ticket-5', 'session-3'),
        ('attendance-other', 'ticket-other', 'session-other'),
      ]) {
        await database.insert(DatabaseConstants.attendance, {
          'id': id,
          'ticket_id': ticketId,
          'session_id': sessionId,
          'checked_in_at': '2026-05-01T09:30:00.000Z',
        });
      }
      for (final (id, userId, sessionId, stars) in [
        ('rating-1', 'participant-1', 'session-1', 5),
        ('rating-2', 'participant-2', 'session-1', 3),
        ('rating-3', 'participant-1', 'session-2', 4),
        ('rating-4', 'participant-1', 'session-3', 2),
        ('rating-other', 'other-participant', 'session-other', 1),
      ]) {
        await database.insert(DatabaseConstants.sessionRatings, {
          'id': id,
          'user_id': userId,
          'session_id': sessionId,
          'stars': stars,
          'rated_at': '2026-05-02T09:00:00.000Z',
        });
      }

      final reports = OrganizerReportService(
        OrganizerManagementService(database),
      );
      final report = await reports.eventReport(
        actor: organizer,
        eventId: 'event-owned',
      );
      expect(report.registrationCount, 4);
      expect(report.attendedParticipantCount, 2);
      expect(report.attendanceCheckInCount, 3);
      expect(report.sessionMetrics.map((metric) => metric.sessionTitle), [
        'الجلسة الأولى',
        'الجلسة الثانية',
      ]);
      expect(report.sessionMetrics.map((metric) => metric.uniqueAttendees), [
        2,
        1,
      ]);
      expect(report.sessionMetrics.map((metric) => metric.checkInCount), [
        2,
        1,
      ]);
      expect(report.sessionMetrics.map((metric) => metric.ratingCount), [2, 1]);
      expect(report.sessionMetrics.first.averageRating, 4);
      expect(report.sessionMetrics.first.ratingDistribution, {
        1: 0,
        2: 0,
        3: 1,
        4: 0,
        5: 1,
      });
      expect(report.ratingCount, 3);
      expect(report.averageRating, 4);
      expect(report.ratingDistribution, {1: 0, 2: 0, 3: 1, 4: 1, 5: 1});
      expect(report.ticketStatusCounts, {
        'issued': 1,
        'used': 1,
        'expired': 1,
        'cancelled': 1,
        'missing': 0,
      });
      expect(report.speakerMetrics, hasLength(2));
      expect(report.speakerMetrics.first.speakerName, 'متحدث أول');
      expect(report.speakerMetrics.first.averageRating, 4);
      expect(report.speakerMetrics.first.sessionCount, 1);

      final expiredOnly = await reports.eventReport(
        actor: organizer,
        eventId: 'event-owned',
        ticketStatus: 'expired',
      );
      expect(expiredOnly.registrationCount, 1);
      expect(expiredOnly.ticketStatusCounts['expired'], 1);
      expect(expiredOnly.attendanceCheckInCount, 0);
      expect(expiredOnly.ratingCount, 0);
      final dateFiltered = await reports.eventReport(
        actor: organizer,
        eventId: 'event-owned',
        from: DateTime.utc(2026, 4, 5),
      );
      expect(dateFiltered.registrationCount, 1);
      expect(dateFiltered.attendedParticipantCount, 1);
      expect(dateFiltered.attendanceCheckInCount, 2);
      expect(dateFiltered.ratingCount, 2);
      expect(dateFiltered.averageRating, 4.5);
      expect(dateFiltered.ticketStatusCounts['used'], 1);
      await expectLater(
        reports.eventReport(actor: organizer, eventId: 'event-other'),
        throwsA(isA<OrganizerCrudFailure>()),
      );

      final summary = await reports.operationalSummary(
        actor: organizer,
        now: DateTime.utc(2026, 4, 1),
      );
      expect(summary.totalEvents, 2);
      expect(summary.totalUniqueParticipants, 2);
      expect(summary.totalCheckIns, 4);
      expect(summary.ratingCount, 4);
      expect(summary.averageRating, 3.5);
      expect(summary.ticketStatusCounts['used'], 2);
      expect(summary.ticketStatusCounts['expired'], 1);
    },
  );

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

  test('يدير المدير جميع الفعاليات مع بقاء المنظم ضمن ملكيته', () async {
    final database = await openTestDatabase();
    final admin = User(
      id: 'admin-1',
      name: 'مدير',
      email: 'admin@example.test',
      role: 'admin',
      createdAt: DateTime.utc(2026, 1, 1),
    );
    await database.insert(
      DatabaseConstants.users,
      userValues(id: organizer.id, role: organizer.role),
    );
    await database.insert(
      DatabaseConstants.users,
      userValues(id: admin.id, role: admin.role),
    );
    final service = OrganizerManagementService(database);
    await service.createEvent(actor: organizer, event: event());
    await service.createEvent(
      actor: admin,
      event: event(id: 'event-admin', organizerId: admin.id),
    );

    expect(await service.listEvents(admin), hasLength(2));
    expect(await service.listEvents(organizer), hasLength(1));
    await service.updateEvent(
      actor: admin,
      event: event().copyWithTitle('تعديل المدير'),
    );
    expect((await service.listEvents(organizer)).single.title, 'تعديل المدير');
    await service.deleteEvent(actor: admin, eventId: 'event-owned');
    expect(await service.listEvents(organizer), isEmpty);
    await expectLater(
      service.createEvent(
        actor: admin,
        event: event(id: 'bad-owner', organizerId: organizer.id),
      ),
      throwsA(isA<OrganizerCrudFailure>()),
    );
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
