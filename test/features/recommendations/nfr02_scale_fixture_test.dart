import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/local_app_data.dart';
import '../../../lib/core/database/database_constants.dart';
import '../../../lib/features/attendance/data/services/qr_attendance_service.dart';
import '../../../lib/features/recommendations/domain/recommendation_engine.dart';
import '../../helpers/database_test_support.dart';
import '../../helpers/organizer_scale_fixture.dart';

void main() {
  test('fixture NFR-02 تتحقق من QR والتوصيات محلياً على حمل 500×50', () async {
    final database = await openTestDatabase();
    final referenceTime = DateTime.now().toUtc();
    final fixture = await OrganizerScaleFixture.seed(
      database,
      participantCount: 500,
      sessionCount: 100,
      sessionsPerParticipant: 10,
      ratingsPerParticipant: 10,
      historicalSessionCount: 50,
      ticketStatus: 'issued',
      referenceTime: referenceTime,
      sessionStartOffset: const Duration(days: 2),
      namespace: 'nfr02-unit',
    );

    expect(fixture.sessionCount, 100);
    expect(fixture.historicalSessionCount, 50);
    expect(fixture.expectedCheckIns, 5000);
    expect(fixture.expectedRatings, 5000);
    expect(
      (await database.query(DatabaseConstants.registrations)).length,
      fixture.participantCount * 2,
    );
    expect(
      (await database.query(
        DatabaseConstants.registrations,
        where: 'event_id = ?',
        whereArgs: [fixture.eventId],
      )).length,
      fixture.participantCount,
    );
    expect((await database.query(DatabaseConstants.tickets)).length, 1000);
    expect(
      (await database.query(DatabaseConstants.attendance)).length,
      fixture.expectedCheckIns,
    );
    expect(
      (await database.query(DatabaseConstants.sessionRatings)).length,
      fixture.expectedRatings,
    );
    final event = await database.findById(
      DatabaseConstants.events,
      fixture.eventId,
    );
    expect(event?['registered_count'], fixture.participantCount);

    final sessions = await database.query(DatabaseConstants.sessions);
    final sessionEndById = {
      for (final row in sessions)
        row['id']! as String: DateTime.parse(row['ends_at']! as String),
    };
    final ratingRows = await database.query(DatabaseConstants.sessionRatings);
    final registrations = await database.query(DatabaseConstants.registrations);
    final userIdByRegistrationId = {
      for (final row in registrations)
        row['id']! as String: row['user_id']! as String,
    };
    final tickets = await database.query(DatabaseConstants.tickets);
    final userIdByTicketId = {
      for (final row in tickets)
        row['id']! as String:
            userIdByRegistrationId[row['registration_id']! as String]!,
    };
    final attendanceRows = await database.query(DatabaseConstants.attendance);
    final attendedUserSessionPairs = {
      for (final row in attendanceRows)
        '${userIdByTicketId[row['ticket_id']! as String]}|${row['session_id']}',
    };
    expect(
      ratingRows.every(
        (row) =>
            DateTime.parse(row['rated_at']! as String)
                .isAfter(sessionEndById[row['session_id']! as String]!),
      ),
      isTrue,
      reason: 'Ratings must follow a completed session in the history fixture.',
    );
    expect(
      ratingRows.every(
        (row) => attendedUserSessionPairs.contains(
          '${row['user_id']}|${row['session_id']}',
        ),
      ),
      isTrue,
      reason: 'Each rating must follow that user’s attendance at the session.',
    );
    final profiles = <String, Map<String, double>>{};
    for (final row in ratingRows) {
      profiles.putIfAbsent(
        row['user_id']! as String,
        () => {},
      )[row['session_id']! as String] = (row['stars']! as num)
          .toDouble();
    }
    final participantProfile = profiles['nfr02-unit-user-0']!;
    expect(
      profiles.entries.any(
        (entry) =>
            entry.key != 'nfr02-unit-user-0' &&
            (RecommendationEngine.pearsonCorrelation(
                      participantProfile,
                      entry.value,
                    ) ??
                    0) >
                0,
      ),
      isTrue,
      reason:
          'Fixture should include positively correlated local peer ratings.',
    );

    final rawQr = 'smart-event://ticket?nonce=${fixture.ticketNonce(0)}';
    expect(TicketQrPayload.parse(rawQr)?.nonce, fixture.ticketNonce(0));
    final preview =
        await QrAttendanceService(database, now: () => referenceTime).preview(
          rawValue: rawQr,
          sessionId: fixture.sessionId(fixture.historicalSessionCount),
          actor: fixture.organizer,
        );
    expect(preview.ticketId, 'nfr02-unit-ticket-0');
    expect(
      (await database.query(DatabaseConstants.attendance)).length,
      fixture.expectedCheckIns,
      reason: 'QR preview is a read-only measurement before organizer confirm.',
    );
    final previewTicket = await database.findById(
      DatabaseConstants.tickets,
      'nfr02-unit-ticket-0',
    );
    expect(previewTicket?['status'], 'issued');

    final appData = LocalAppData.testing(
      database,
      scopeUid: fixture.organizer.id,
    );
    final recommendations = await appData.recommendationsForUser(
      'nfr02-unit-user-0',
    );
    expect(recommendations, hasLength(5));
    expect(
      recommendations.every(
        (session) => session.startsAt.isAfter(referenceTime),
      ),
      isTrue,
    );

    final chronologicalIds = [
      for (
        var index = fixture.historicalSessionCount;
        index < fixture.historicalSessionCount + 5;
        index++
      )
        fixture.sessionId(index),
    ];
    final topicTitlesBySessionIndex = {
      1: 'التسويق الرقمي',
      2: 'الذكاء الاصطناعي',
      3: 'الأمن السيبراني',
      50: 'التسويق الرقمي',
      51: 'الذكاء الاصطناعي',
      52: 'الأمن السيبراني',
    };
    for (final entry in topicTitlesBySessionIndex.entries) {
      await database.update(
        DatabaseConstants.sessions,
        {'title': entry.value},
        where: 'id = ?',
        whereArgs: [fixture.sessionId(entry.key)],
      );
    }
    for (var index = 0; index < fixture.historicalSessionCount; index++) {
      final sessionId = fixture.sessionId(index);
      final changed = await database.update(
        DatabaseConstants.sessionRatings,
        {
          'rated_at': sessionEndById[sessionId]!
              .subtract(const Duration(seconds: 1))
              .toIso8601String(),
        },
        where: 'session_id = ?',
        whereArgs: [sessionId],
      );
      expect(changed, greaterThan(0));
    }
    expect(
      (await appData.recommendationsForUser('nfr02-unit-user-0'))
          .map((session) => session.id),
      chronologicalIds,
      reason: 'Ratings before session end are not eligible history.',
    );

    Future<void> setRatingTime({
      required String userId,
      required int sessionIndex,
      required DateTime ratedAt,
    }) async {
      final changed = await database.update(
        DatabaseConstants.sessionRatings,
        {'rated_at': ratedAt.toIso8601String()},
        where: 'user_id = ? AND session_id = ?',
        whereArgs: [userId, fixture.sessionId(sessionIndex)],
      );
      expect(changed, 1);
    }

    Future<void> setValidRatingTime({
      required String userId,
      required int sessionIndex,
    }) => setRatingTime(
      userId: userId,
      sessionIndex: sessionIndex,
      ratedAt: sessionEndById[fixture.sessionId(sessionIndex)]!.add(
        const Duration(hours: 1),
      ),
    );

    for (final sessionIndex in [1, 2, 3]) {
      await setValidRatingTime(
        userId: 'nfr02-unit-user-0',
        sessionIndex: sessionIndex,
      );
    }
    final personalOnlyIds = (await appData.recommendationsForUser(
      'nfr02-unit-user-0',
    )).map((session) => session.id).toList();
    expect(personalOnlyIds, isNot(equals(chronologicalIds)));
    for (final sessionIndex in [1, 2, 3]) {
      final sessionId = fixture.sessionId(sessionIndex);
      await setRatingTime(
        userId: 'nfr02-unit-user-0',
        sessionIndex: sessionIndex,
        ratedAt: sessionEndById[sessionId]!.subtract(
          const Duration(seconds: 1),
        ),
      );
    }
    expect(
      (await appData.recommendationsForUser('nfr02-unit-user-0'))
          .map((session) => session.id),
      chronologicalIds,
      reason: 'حتى تقييم المشارك نفسه لا يدخل ملف التفضيل قبل نهاية الجلسة.',
    );

    for (final sessionIndex in [1, 2, 3]) {
      await setValidRatingTime(
        userId: 'nfr02-unit-user-0',
        sessionIndex: sessionIndex,
      );
      await setValidRatingTime(
        userId: 'nfr02-unit-user-1',
        sessionIndex: sessionIndex,
      );
    }
    final withoutAttendanceRating = (await appData.recommendationsForUser(
      'nfr02-unit-user-0',
    )).map((session) => session.id).toList();
    final unattendedHistoryId = fixture.sessionId(20);
    await database.insert(DatabaseConstants.sessionRatings, {
      'id': 'nfr02-invalid-unattended-history-rating',
      'user_id': 'nfr02-unit-user-1',
      'session_id': unattendedHistoryId,
      'stars': 5,
      'rated_at': referenceTime.toIso8601String(),
    });
    expect(
      (await appData.recommendationsForUser('nfr02-unit-user-0'))
          .map((session) => session.id),
      withoutAttendanceRating,
      reason: 'تقييم جلسة منتهية بلا حضور موثق لا يدخل ملف النظير.',
    );

    final upcomingSessionId = fixture.sessionId(fixture.historicalSessionCount);
    await database.insert(DatabaseConstants.sessionRatings, {
      'id': 'nfr02-invalid-future-peer-rating',
      'user_id': 'nfr02-unit-user-1',
      'session_id': upcomingSessionId,
      'stars': 5,
      'rated_at': referenceTime.toIso8601String(),
    });
    expect(
      (await appData.recommendationsForUser('nfr02-unit-user-0'))
          .map((session) => session.id),
      withoutAttendanceRating,
      reason: 'rating مرشح قادم لا يغير ترتيب التوصيات.',
    );
  }, timeout: const Timeout(Duration(minutes: 2)));
}
