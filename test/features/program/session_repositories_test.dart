import 'package:flutter_test/flutter_test.dart';

import '../../../lib/features/program/data/models/saved_session_model.dart';
import '../../../lib/features/program/data/repositories/saved_session_repository_impl.dart';
import '../../../lib/features/program/data/repositories/session_repository_impl.dart';
import '../../../lib/features/program/domain/entities/saved_session.dart';
import '../../../lib/features/program/domain/entities/session.dart';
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
}) => Session(
  id: id,
  eventId: 'event-1',
  roomId: roomId,
  title: title,
  description: '',
  startsAt: DateTime.utc(2026, 5, 1, 10),
  endsAt: endBeforeStart
      ? DateTime.utc(2026, 5, 1, 9)
      : DateTime.utc(2026, 5, 1, 11),
);
