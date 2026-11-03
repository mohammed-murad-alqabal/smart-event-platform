import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/local_app_data.dart';
import '../../../lib/core/sync/sync_queue_repository.dart';
import '../../../lib/features/ratings/domain/session_rating_failure.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('يسمح بالتقييم بعد الحضور ويعرض التقييم المحفوظ', () async {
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
      'title': 'جلسة اختبار',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    await database.insert('registrations', {
      'id': 'registration-1',
      'event_id': 'event-1',
      'user_id': 'participant-1',
      'created_at': '2026-04-01T09:00:00.000Z',
    });
    await database.insert('tickets', {
      'id': 'ticket-1',
      'registration_id': 'registration-1',
      'qr_nonce': 'nonce-1',
      'issued_at': '2026-04-01T09:00:00.000Z',
      'status': 'used',
    });
    await database.insert('attendance', {
      'id': 'attendance-1',
      'ticket_id': 'ticket-1',
      'session_id': 'session-1',
      'checked_in_at': '2026-05-01T10:05:00.000Z',
    });

    final data = LocalAppData.testing(database);
    final before = await data.sessionRatingStatus(
      userId: 'participant-1',
      sessionId: 'session-1',
    );
    expect(before.canRate, isTrue);

    await data.rateSession(
      userId: 'participant-1',
      sessionId: 'session-1',
      stars: 4,
    );
    final after = await data.sessionRatingStatus(
      userId: 'participant-1',
      sessionId: 'session-1',
    );
    expect(after.canRate, isFalse);
    expect(after.rating?.stars, 4);
    final participantOutbox = await SyncQueueRepository(database)
        .pending(ownerUid: 'participant-1');
    expect(
      participantOutbox.where((operation) => operation.entityType == 'rating'),
      hasLength(1),
    );
  });

  test('يرفض التقييم قبل الحضور أو بتقييم خارج النطاق', () async {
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
      'title': 'جلسة اختبار',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    expect(
      () => LocalAppData.testing(
        database,
      ).rateSession(userId: 'participant-1', sessionId: 'session-1', stars: 6),
      throwsA(isA<SessionRatingFailure>()),
    );
  });
}
