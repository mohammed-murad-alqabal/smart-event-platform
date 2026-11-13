import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/local_app_data.dart';
import '../../lib/core/database/database_constants.dart';
import '../helpers/database_test_support.dart';

void main() {
  test(
    'يستخدم التقييم التاريخي المؤهل محلياً ويتجاهل ratings المرشحين القادمة',
    () async {
      final database = await openTestDatabase();
      final now = DateTime.now().toUtc();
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
      await database.insert(
        DatabaseConstants.events,
        eventValues(id: 'event-sports', organizerId: 'organizer')
          ..['purpose'] = 'الرياضة واللياقة'
          ..['tracks_json'] = '["التدريب","الصحة"]',
      );
      final sessions = [
        (
          'rated-ai',
          'مقدمة الذكاء الاصطناعي',
          now.subtract(const Duration(days: 5)),
        ),
        ('rated-data', 'تحليل البيانات', now.subtract(const Duration(days: 4))),
        (
          'rated-design',
          'تصميم المنتجات الرقمية',
          now.subtract(const Duration(days: 3)),
        ),
        (
          'candidate-ai',
          'تطبيقات الذكاء الاصطناعي',
          now.add(const Duration(days: 1)),
        ),
        (
          'candidate-other',
          'التسويق الرياضي',
          now.add(const Duration(days: 2)),
        ),
      ];
      for (final entry in sessions) {
        await database.insert(DatabaseConstants.sessions, {
          'id': entry.$1,
          'event_id': entry.$1 == 'candidate-other'
              ? 'event-sports'
              : 'event-ai',
          'title': entry.$2,
          'description': '',
          'starts_at': entry.$3.toIso8601String(),
          'ends_at': entry.$3.add(const Duration(hours: 1)).toIso8601String(),
        });
      }

      final historySessionIds = {'rated-ai', 'rated-data', 'rated-design'};
      for (final userId in [
        'participant-me',
        'participant-similar',
        'participant-opposite',
      ]) {
        final registrationId = 'registration-$userId';
        final ticketId = 'ticket-$userId';
        await database.insert(DatabaseConstants.registrations, {
          'id': registrationId,
          'event_id': 'event-ai',
          'user_id': userId,
          'created_at': now
              .subtract(const Duration(days: 30))
              .toIso8601String(),
        });
        await database.insert(DatabaseConstants.tickets, {
          'id': ticketId,
          'registration_id': registrationId,
          'qr_nonce': 'nonce-$userId',
          'issued_at': now.subtract(const Duration(days: 30)).toIso8601String(),
          'status': 'used',
        });
        for (final sessionId in historySessionIds) {
          final session = sessions.firstWhere((entry) => entry.$1 == sessionId);
          await database.insert(DatabaseConstants.attendance, {
            'id': 'attendance-$userId-$sessionId',
            'ticket_id': ticketId,
            'session_id': sessionId,
            'checked_in_at': session.$3
                .add(const Duration(minutes: 30))
                .toIso8601String(),
          });
        }
      }

      Future<void> rating(String userId, String sessionId, int stars) =>
          database.insert(DatabaseConstants.sessionRatings, {
            'id': 'rating-$userId-$sessionId',
            'user_id': userId,
            'session_id': sessionId,
            'stars': stars,
            'rated_at': now.toIso8601String(),
          });

      await rating('participant-me', 'rated-ai', 5);
      await rating('participant-me', 'rated-data', 1);
      await rating('participant-me', 'rated-design', 4);
      await rating('participant-similar', 'rated-ai', 5);
      await rating('participant-similar', 'rated-data', 1);
      await rating('participant-similar', 'rated-design', 4);
      await rating('participant-opposite', 'rated-ai', 1);
      await rating('participant-opposite', 'rated-data', 5);
      await rating('participant-opposite', 'rated-design', 2);

      final queuedBefore = await database.query(
        DatabaseConstants.syncOperations,
      );
      final recommendations = await data.recommendationsForUser(
        'participant-me',
      );
      final queuedAfter = await database.query(
        DatabaseConstants.syncOperations,
      );

      expect(recommendations, hasLength(2));
      final baselineIds = recommendations.map((session) => session.id).toList();
      expect(baselineIds, containsAll(['candidate-ai', 'candidate-other']));
      expect(queuedAfter, hasLength(queuedBefore.length));

      final unattendedHistoryStart = now.subtract(const Duration(days: 2));
      await database.insert(DatabaseConstants.sessions, {
        'id': 'unattended-ai',
        'event_id': 'event-ai',
        'title': 'الذكاء الاصطناعي بلا حضور',
        'description': '',
        'starts_at': unattendedHistoryStart.toIso8601String(),
        'ends_at': unattendedHistoryStart
            .add(const Duration(hours: 1))
            .toIso8601String(),
      });
      await rating('participant-similar', 'unattended-ai', 5);
      // Deliberately invalid direct ratings on future sessions: both lack
      // attendance and the sessions have not ended.
      await rating('participant-similar', 'candidate-ai', 5);
      await rating('participant-opposite', 'candidate-other', 5);
      final afterInvalidRows = await data.recommendationsForUser(
        'participant-me',
      );
      expect(
        afterInvalidRows.map((session) => session.id),
        baselineIds,
        reason: 'لا يغير صف تاريخي بلا حضور أو rating مباشر لمرشح قادم ترتيب التوصيات.',
      );
      expect(
        await database.query(DatabaseConstants.syncOperations),
        hasLength(queuedBefore.length),
      );
    },
  );
}
