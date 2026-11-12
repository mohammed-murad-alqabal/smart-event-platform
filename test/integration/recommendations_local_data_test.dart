import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/local_app_data.dart';
import '../../lib/core/database/database_constants.dart';
import '../helpers/database_test_support.dart';

void main() {
  test('يستخدم Pearson ومحاور SQLite محلياً دون كتابة إلى outbox', () async {
    final database = await openTestDatabase();
    final data = LocalAppData.testing(database, scopeUid: 'participant-me');
    for (final user in [
      userValues(id: 'organizer', role: 'organizer'),
      userValues(id: 'participant-me'),
      userValues(id: 'participant-similar'),
      userValues(id: 'participant-opposite'),
    ]) {
      await database.insert(DatabaseConstants.users, user);
    }
    await database.insert(
      DatabaseConstants.events,
      eventValues(id: 'event-ai', organizerId: 'organizer')
        ..['purpose'] = 'الذكاء الاصطناعي والبيانات'
        ..['tracks_json'] = '["الذكاء الاصطناعي","تحليل البيانات"]',
    );
    for (final entry in [
      ('rated-ai', 'مقدمة الذكاء الاصطناعي', '2027-01-01T09:00:00.000Z'),
      ('rated-data', 'تحليل البيانات', '2027-01-02T09:00:00.000Z'),
      ('rated-design', 'تصميم المنتجات الرقمية', '2027-01-02T12:00:00.000Z'),
      ('candidate-ai', 'تطبيقات الذكاء الاصطناعي', '2027-01-03T09:00:00.000Z'),
      ('candidate-other', 'التسويق الرياضي', '2027-01-04T09:00:00.000Z'),
    ]) {
      await database.insert(DatabaseConstants.sessions, {
        'id': entry.$1,
        'event_id': 'event-ai',
        'title': entry.$2,
        'description': '',
        'starts_at': entry.$3,
        'ends_at': DateTime.parse(entry.$3)
            .add(const Duration(hours: 1))
            .toIso8601String(),
      });
    }

    Future<void> rating(String userId, String sessionId, int stars) =>
        database.insert(DatabaseConstants.sessionRatings, {
          'id': 'rating-$userId-$sessionId',
          'user_id': userId,
          'session_id': sessionId,
          'stars': stars,
          'rated_at': '2026-12-01T00:00:00.000Z',
        });

    await rating('participant-me', 'rated-ai', 5);
    await rating('participant-me', 'rated-data', 1);
    await rating('participant-me', 'rated-design', 4);
    await rating('participant-similar', 'rated-ai', 5);
    await rating('participant-similar', 'rated-data', 1);
    await rating('participant-similar', 'rated-design', 4);
    await rating('participant-similar', 'candidate-ai', 5);
    await rating('participant-opposite', 'rated-ai', 1);
    await rating('participant-opposite', 'rated-data', 5);
    await rating('participant-opposite', 'rated-design', 2);
    await rating('participant-opposite', 'candidate-other', 5);

    final queuedBefore = await database.query(DatabaseConstants.syncOperations);
    final recommendations = await data.recommendationsForUser('participant-me');
    final queuedAfter = await database.query(DatabaseConstants.syncOperations);

    expect(recommendations.first.id, 'candidate-ai');
    expect(recommendations, hasLength(2));
    expect(queuedAfter, hasLength(queuedBefore.length));
  });
}
