import 'package:flutter_test/flutter_test.dart';

import '../../../lib/features/program/data/models/saved_session_model.dart';
import '../../../lib/features/program/data/repositories/saved_session_repository_impl.dart';
import '../../../lib/features/program/data/repositories/session_repository_impl.dart';
import '../../../lib/features/program/data/repositories/room_repository_impl.dart';
import '../../../lib/features/program/data/repositories/speaker_repository_impl.dart';
import '../../../lib/features/program/domain/entities/saved_session.dart';
import '../../../lib/features/program/domain/entities/session.dart';
import '../../../lib/features/program/domain/entities/room.dart';
import '../../../lib/features/program/domain/entities/speaker.dart';
import '../../../lib/core/database/database_constants.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test(
    'ينفذ SessionRepositoryImpl دورة الحفظ والقراءة والتعديل والحذف',
    () async {
      final database = await openTestDatabase();
      await database.insert(
        'users',
        userValues(id: 'organizer-1', role: 'organizer'),
      );
      await database.insert(
        'events',
        eventValues(id: 'event-1', organizerId: 'organizer-1'),
      );
      final repository = SessionRepositoryImpl(database);
      final session = _session('session-1', 'عنوان قديم');

      await repository.save(session);
      expect(
        (await repository.listByEvent('event-1')).single.title,
        'عنوان قديم',
      );

      await repository.update(_session('session-1', 'عنوان محدث'));
      expect((await repository.findById('session-1'))?.title, 'عنوان محدث');

      await repository.delete('session-1');
      expect(await repository.findById('session-1'), isNull);
    },
  );

  test(
    'يرفض SessionRepositoryImpl الفترة غير الصحيحة والعلاقات غير المنتمية',
    () async {
      final database = await openTestDatabase();
      await database.insert(
        'users',
        userValues(id: 'organizer-1', role: 'organizer'),
      );
      await database.insert(
        'events',
        eventValues(id: 'event-1', organizerId: 'organizer-1'),
      );
      await database.insert(
        'events',
        eventValues(id: 'event-2', organizerId: 'organizer-1'),
      );
      await database.insert('rooms', {
        'id': 'room-2',
        'event_id': 'event-2',
        'name': 'قاعة أخرى',
        'capacity': 50,
      });
      final repository = SessionRepositoryImpl(database);

      expect(
        () =>
            repository.save(_session('bad-time', 'جلسة', endBeforeStart: true)),
        throwsA(isA<SessionRepositoryFailure>()),
      );
      expect(
        () => repository.save(_session('bad-room', 'جلسة', roomId: 'room-2')),
        throwsA(isA<SessionRepositoryFailure>()),
      );
    },
  );

  test(
    'يرفض SessionRepositoryImpl جلسة خارج نطاق الفعالية أو فوق سعة القاعة',
    () async {
      final database = await openTestDatabase();
      await database.insert(
        'users',
        userValues(id: 'organizer-1', role: 'organizer'),
      );
      await database.insert(
        'events',
        eventValues(
          id: 'event-1',
          organizerId: 'organizer-1',
          startsAt: DateTime.utc(2026, 5, 1, 9),
          endsAt: DateTime.utc(2026, 5, 1, 18),
        ),
      );
      await database.insert('rooms', {
        'id': 'room-1',
        'event_id': 'event-1',
        'name': 'قاعة رئيسية',
        'capacity': 20,
      });
      final repository = SessionRepositoryImpl(database);

      expect(
        () => repository.save(
          _session(
            'outside-event',
            'جلسة خارج النطاق',
            startsAt: DateTime.utc(2026, 5, 1, 8),
            endsAt: DateTime.utc(2026, 5, 1, 10),
          ),
        ),
        throwsA(isA<SessionRepositoryFailure>()),
      );
      expect(
        () => repository.save(
          _session(
            'oversized',
            'جلسة كبيرة',
            roomId: 'room-1',
            maxAttendees: 21,
          ),
        ),
        throwsA(isA<SessionRepositoryFailure>()),
      );
    },
  );

  test('يرفض SessionRepositoryImpl جلسة متداخلة في نفس القاعة', () async {
    final database = await openTestDatabase();
    await database.insert(
      'users',
      userValues(id: 'organizer-1', role: 'organizer'),
    );
    await database.insert(
      'events',
      eventValues(
        id: 'event-1',
        organizerId: 'organizer-1',
        startsAt: DateTime.utc(2026, 5, 1, 9),
        endsAt: DateTime.utc(2026, 5, 1, 18),
      ),
    );
    await database.insert('rooms', {
      'id': 'room-1',
      'event_id': 'event-1',
      'name': 'قاعة رئيسية',
      'capacity': 50,
    });
    final repository = SessionRepositoryImpl(database);
    await repository.save(
      _session(
        'session-1',
        'الجلسة الأولى',
        roomId: 'room-1',
        startsAt: DateTime.utc(2026, 5, 1, 10),
        endsAt: DateTime.utc(2026, 5, 1, 11),
      ),
    );

    expect(
      () => repository.save(
        _session(
          'session-2',
          'الجلسة المتداخلة',
          roomId: 'room-1',
          startsAt: DateTime.utc(2026, 5, 1, 10, 30),
          endsAt: DateTime.utc(2026, 5, 1, 11, 30),
        ),
      ),
      throwsA(isA<SessionRepositoryFailure>()),
    );
  });

  test('يحمي مستودعا القاعة والمتحدث مرتبطاتهما بالجلسات', () async {
    final database = await openTestDatabase();
    await database.insert(
      'users',
      userValues(id: 'organizer-1', role: 'organizer'),
    );
    await database.insert(
      'events',
      eventValues(
        id: 'event-1',
        organizerId: 'organizer-1',
        startsAt: DateTime.utc(2026, 5, 1, 9),
        endsAt: DateTime.utc(2026, 5, 1, 18),
      ),
    );

    const room = Room(
      id: 'room-1',
      eventId: 'event-1',
      name: 'قاعة رئيسية',
      capacity: 50,
    );
    final roomRepository = RoomRepositoryImpl(database);
    await roomRepository.save(room);

    const speaker = Speaker(
      id: 'speaker-1',
      eventId: 'event-1',
      name: 'متحدث رئيسي',
      bio: '',
    );
    final speakerRepository = SpeakerRepositoryImpl(database);
    await speakerRepository.save(speaker);

    final sessionRepository = SessionRepositoryImpl(database);
    await sessionRepository.save(
      _session(
        'session-1',
        'جلسة الموارد',
        roomId: 'room-1',
        speakerId: 'speaker-1',
        maxAttendees: 40,
      ),
    );

    expect(
      () => roomRepository.update(
        const Room(
          id: 'room-1',
          eventId: 'event-1',
          name: 'قاعة رئيسية',
          capacity: 30,
        ),
      ),
      throwsA(isA<RoomRepositoryFailure>()),
    );
    expect(
      () => roomRepository.delete('room-1'),
      throwsA(isA<RoomRepositoryFailure>()),
    );
    expect(
      () => speakerRepository.delete('speaker-1'),
      throwsA(isA<SpeakerRepositoryFailure>()),
    );
  });

  test('يحمي المستودع حذف جلسة لها حضور أو تقييم', () async {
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
      'id': 'session-history',
      'event_id': 'event-1',
      'title': 'جلسة ذات سجل',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    await database.insert(
      DatabaseConstants.registrations,
      registrationValues(
        id: 'registration-history',
        eventId: 'event-1',
        userId: 'participant-1',
      ),
    );
    await database.insert(DatabaseConstants.tickets, {
      'id': 'ticket-history',
      'registration_id': 'registration-history',
      'qr_nonce': 'nonce-history',
      'issued_at': '2026-04-01T09:00:00.000Z',
      'status': 'used',
    });

    final repository = SessionRepositoryImpl(database);
    await database.insert(DatabaseConstants.attendance, {
      'id': 'attendance-history',
      'ticket_id': 'ticket-history',
      'session_id': 'session-history',
      'checked_in_at': '2026-05-01T10:05:00.000Z',
    });
    await expectLater(
      repository.delete('session-history'),
      throwsA(isA<SessionRepositoryFailure>()),
    );

    await database.delete(
      DatabaseConstants.attendance,
      where: 'id = ?',
      whereArgs: const ['attendance-history'],
    );
    await database.insert(DatabaseConstants.sessionRatings, {
      'id': 'rating-history',
      'user_id': 'participant-1',
      'session_id': 'session-history',
      'stars': 5,
      'rated_at': '2026-05-02T09:00:00.000Z',
    });
    await expectLater(
      repository.delete('session-history'),
      throwsA(isA<SessionRepositoryFailure>()),
    );
  });

  test('يحفظ SavedSession مرة واحدة ويعيدها للمستخدم', () async {
    final database = await openTestDatabase();
    await database.insert(
      'users',
      userValues(id: 'organizer-1', role: 'organizer'),
    );
    await database.insert('users', userValues(id: 'participant-1'));
    await database.insert(
      'events',
      eventValues(id: 'event-1', organizerId: 'organizer-1'),
    );
    await database.insert('sessions', {
      'id': 'session-1',
      'event_id': 'event-1',
      'title': 'جلسة محفوظة',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    final repository = SavedSessionRepositoryImpl(database);
    final saved = SavedSession(
      id: 'saved-1',
      userId: 'participant-1',
      sessionId: 'session-1',
      savedAt: DateTime.utc(2026, 4, 1),
    );

    await repository.save(saved);
    await repository.save(SavedSessionModel.fromEntity(saved));
    expect(await repository.isSaved('participant-1', 'session-1'), isTrue);
    expect((await repository.listForUser('participant-1')), hasLength(1));

    await repository.delete('participant-1', 'session-1');
    expect(await repository.isSaved('participant-1', 'session-1'), isFalse);
  });
}

Session _session(
  String id,
  String title, {
  bool endBeforeStart = false,
  String? roomId,
  String? speakerId,
  DateTime? startsAt,
  DateTime? endsAt,
  int? maxAttendees,
}) => Session(
  id: id,
  eventId: 'event-1',
  roomId: roomId,
  speakerId: speakerId,
  title: title,
  description: '',
  startsAt: startsAt ?? DateTime.utc(2026, 5, 1, 10),
  endsAt: endBeforeStart
      ? DateTime.utc(2026, 5, 1, 9)
      : (endsAt ?? DateTime.utc(2026, 5, 1, 11)),
  maxAttendees: maxAttendees,
);
