import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/features/events/data/repositories/event_repository_impl.dart';
import '../../../lib/features/events/data/models/event_model.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('يحفظ مستودع الفعاليات ويسترجعها ويحدثها ويحذفها', () async {
    final database = await openTestDatabase();
    await database.insert(
      DatabaseConstants.users,
      userValues(role: 'organizer'),
    );
    final repository = EventRepositoryImpl(database);
    final event = EventModel.fromMap(eventValues());

    await repository.save(event);
    expect((await repository.findById(event.id))?.title, 'فعالية اختبارية');
    expect((await repository.list(organizerId: 'user-1')), hasLength(1));

    await repository.update(event);
    await repository.delete(event.id);
    expect(await repository.findById(event.id), isNull);
  });

  test('يرفض مستودع الفعاليات نطاقاً أو سعة أو حالة نشر غير صحيحة', () async {
    final database = await openTestDatabase();
    await database.insert(
      DatabaseConstants.users,
      userValues(role: 'organizer'),
    );
    final repository = EventRepositoryImpl(database);
    final valid = EventModel.fromMap(eventValues());

    expect(
      () => repository.save(
        valid.copyWith(
          startsAt: DateTime.utc(2026, 5, 2),
          endsAt: DateTime.utc(2026, 5, 1),
        ),
      ),
      throwsA(isA<EventRepositoryFailure>()),
    );
    expect(
      () => repository.save(valid.copyWith(capacity: 0)),
      throwsA(isA<EventRepositoryFailure>()),
    );
    expect(
      () => repository.save(valid.copyWith(isPublished: true, status: 'draft')),
      throwsA(isA<EventRepositoryFailure>()),
    );
  });

  test('لا يخفض مستودع الفعاليات السعة أو الفترة بما يبطل الجلسات', () async {
    final database = await openTestDatabase();
    await database.insert(
      DatabaseConstants.users,
      userValues(role: 'organizer'),
    );
    await database.insert(
      DatabaseConstants.users,
      userValues(id: 'participant-1', role: 'participant'),
    );
    final repository = EventRepositoryImpl(database);
    final valid = EventModel.fromMap(eventValues());
    await repository.save(valid);
    await database.insert(
      DatabaseConstants.registrations,
      registrationValues(eventId: valid.id, userId: 'participant-1'),
    );

    expect(
      () => repository.update(valid.copyWith(capacity: 0)),
      throwsA(isA<EventRepositoryFailure>()),
    );

    await database.insert(DatabaseConstants.sessions, {
      'id': 'session-1',
      'event_id': valid.id,
      'room_id': null,
      'speaker_id': null,
      'title': 'جلسة قائمة',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
      'max_attendees': null,
    });

    expect(
      () => repository.update(
        valid.copyWith(startsAt: DateTime.utc(2026, 5, 1, 10, 30)),
      ),
      throwsA(isA<EventRepositoryFailure>()),
    );
  });

  test('لا يحتسب مستودع الفعاليات تذكرة ملغاة عند خفض السعة', () async {
    final database = await openTestDatabase();
    await database.insert(
      DatabaseConstants.users,
      userValues(role: 'organizer'),
    );
    await database.insert(
      DatabaseConstants.users,
      userValues(id: 'participant-1', role: 'participant'),
    );
    final repository = EventRepositoryImpl(database);
    final valid = EventModel.fromMap(eventValues());
    await repository.save(valid);
    await database.insert(
      DatabaseConstants.registrations,
      registrationValues(eventId: valid.id, userId: 'participant-1'),
    );
    await database.insert(DatabaseConstants.tickets, {
      'id': 'ticket-cancelled',
      'registration_id': 'registration-1',
      'qr_nonce': 'nonce-cancelled',
      'issued_at': '2026-04-01T09:00:00.000Z',
      'status': 'cancelled',
    });

    await repository.update(valid.copyWith(capacity: 1));
    expect((await repository.findById(valid.id))?.capacity, 1);
  });

  test('لا يحذف مستودع الفعاليات فعالية مرتبطة بموارد قائمة', () async {
    final database = await openTestDatabase();
    await database.insert(
      DatabaseConstants.users,
      userValues(role: 'organizer'),
    );
    final repository = EventRepositoryImpl(database);
    final valid = EventModel.fromMap(eventValues());
    await repository.save(valid);
    await database.insert(DatabaseConstants.rooms, {
      'id': 'room-1',
      'event_id': valid.id,
      'name': 'قاعة رئيسية',
      'capacity': 50,
    });

    expect(
      () => repository.delete(valid.id),
      throwsA(isA<EventRepositoryFailure>()),
    );
  });
}
