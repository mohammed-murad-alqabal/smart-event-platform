import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/local_app_data.dart';
import '../../../lib/core/database/database_constants.dart';
import '../../../lib/core/database/sqflite_local_database.dart';
import '../../../lib/core/sync/sync_queue_repository.dart';
import '../../../lib/features/ratings/domain/session_rating_failure.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('يسمح بتقييم واحد بعد الحضور ويحفظ الدرجة والوقت المحلي', () async {
    final fixture = await _ratingFixture(attended: true);
    final data = fixture.data;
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
    expect(after.rating?.ratedAt.isUtc, isTrue);
    final rows = await fixture.database.query(DatabaseConstants.sessionRatings);
    expect(rows, hasLength(1));
    final participantOutbox = await SyncQueueRepository(fixture.database)
        .pending(ownerUid: 'participant-1');
    expect(
      participantOutbox.where((operation) => operation.entityType == 'rating'),
      hasLength(1),
    );
  });

  test('يرفض درجة صالحة قبل حضور التذكرة للجلسة ولا يكتب شيئاً', () async {
    final fixture = await _ratingFixture(attended: false);
    final before = await fixture.data.sessionRatingStatus(
      userId: 'participant-1',
      sessionId: 'session-1',
    );
    expect(before.hasAttended, isFalse);
    expect(before.canRate, isFalse);

    await expectLater(
      fixture.data.rateSession(
        userId: 'participant-1',
        sessionId: 'session-1',
        stars: 5,
      ),
      throwsA(isA<SessionRatingFailure>()),
    );
    expect(
      await fixture.database.query(DatabaseConstants.sessionRatings),
      isEmpty,
    );
    final outbox = await SyncQueueRepository(fixture.database)
        .pending(ownerUid: 'participant-1');
    expect(outbox.where((item) => item.entityType == 'rating'), isEmpty);
  });

  test('يرفض التقييم الثاني ولا يضاعف الصف أو عملية outbox', () async {
    final fixture = await _ratingFixture(attended: true);
    await fixture.data.rateSession(
      userId: 'participant-1',
      sessionId: 'session-1',
      stars: 3,
    );

    await expectLater(
      fixture.data.rateSession(
        userId: 'participant-1',
        sessionId: 'session-1',
        stars: 5,
      ),
      throwsA(isA<SessionRatingFailure>()),
    );
    final rows = await fixture.database.query(DatabaseConstants.sessionRatings);
    expect(rows, hasLength(1));
    expect(rows.single['stars'], 3);
    final outbox = await SyncQueueRepository(fixture.database)
        .pending(ownerUid: 'participant-1');
    expect(outbox.where((item) => item.entityType == 'rating'), hasLength(1));
  });

  test('يرفض الدرجات خارج النطاق من 1 إلى 5', () async {
    final fixture = await _ratingFixture(attended: true);
    for (final stars in [0, 6]) {
      await expectLater(
        fixture.data.rateSession(
          userId: 'participant-1',
          sessionId: 'session-1',
          stars: stars,
        ),
        throwsA(isA<SessionRatingFailure>()),
      );
    }
    expect(
      await fixture.database.query(DatabaseConstants.sessionRatings),
      isEmpty,
    );
  });
}

Future<({LocalAppData data, SqfliteLocalDatabase database})> _ratingFixture({
  required bool attended,
}) async {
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
    'qr_nonce': 'nonce-1',
    'issued_at': '2026-04-01T09:00:00.000Z',
    'status': 'used',
  });
  if (attended) {
    await database.insert(DatabaseConstants.attendance, {
      'id': 'attendance-1',
      'ticket_id': 'ticket-1',
      'session_id': 'session-1',
      'checked_in_at': '2026-05-01T10:05:00.000Z',
    });
  }
  return (
    data: LocalAppData.testing(database, scopeUid: 'participant-1'),
    database: database,
  );
}
