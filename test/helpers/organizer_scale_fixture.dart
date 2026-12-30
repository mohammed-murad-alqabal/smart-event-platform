import '../../lib/core/database/database_constants.dart';
import '../../lib/core/database/local_database.dart';
import '../../lib/features/auth/domain/entities/user.dart';

final class OrganizerScaleFixture {
  const OrganizerScaleFixture({
    required this.organizer,
    required this.eventId,
    required this.participantCount,
    required this.sessionCount,
    required this.sessionsPerParticipant,
    required this.ratingsPerParticipant,
    required this.historicalSessionCount,
    required this.namespace,
  });

  final User organizer;
  final String eventId;
  final int participantCount;
  final int sessionCount;
  final int sessionsPerParticipant;
  final int ratingsPerParticipant;
  final int historicalSessionCount;
  final String namespace;

  int get expectedCheckIns => participantCount * sessionsPerParticipant;
  int get expectedRatings => participantCount * ratingsPerParticipant;
  String sessionId(int index) => '$namespace-session-$index';
  String ticketNonce(int index) => '$namespace-nonce-$index';

  static Future<OrganizerScaleFixture> seed(
    LocalDatabase database, {
    int participantCount = 500,
    int sessionCount = 50,
    int sessionsPerParticipant = 10,
    int ratingsPerParticipant = 1,
    int historicalSessionCount = 0,
    String ticketStatus = 'used',
    DateTime? referenceTime,
    Duration sessionStartOffset = Duration.zero,
    String namespace = 'scale',
  }) async {
    if (sessionCount <= 0) {
      throw ArgumentError.value(sessionCount, 'sessionCount');
    }
    if (historicalSessionCount < 0 || historicalSessionCount >= sessionCount) {
      throw ArgumentError.value(
        historicalSessionCount,
        'historicalSessionCount',
      );
    }
    final ratingPoolSize = historicalSessionCount == 0
        ? sessionCount
        : historicalSessionCount;
    if (sessionsPerParticipant < 0 || sessionsPerParticipant > ratingPoolSize) {
      throw ArgumentError.value(
        sessionsPerParticipant,
        'sessionsPerParticipant',
      );
    }
    if (ratingsPerParticipant < 0 || ratingsPerParticipant > ratingPoolSize) {
      throw ArgumentError.value(ratingsPerParticipant, 'ratingsPerParticipant');
    }
    final reference = (referenceTime ?? DateTime.utc(2026, 5, 1, 9)).toUtc();
    final organizerId = '$namespace-organizer';
    final eventId = '$namespace-event';
    final historyEventId = '$namespace-history-event';
    final upcomingSessionCount = sessionCount - historicalSessionCount;
    final currentEventEnd = reference
        .add(sessionStartOffset)
        .add(Duration(hours: upcomingSessionCount + 2));
    final historyStart = reference.subtract(
      Duration(days: historicalSessionCount + 2),
    );
    final historyEnd = reference.subtract(const Duration(days: 1));
    final organizer = User(
      id: organizerId,
      name: 'منظم القياس',
      email: '$organizerId@example.test',
      role: 'organizer',
      createdAt: reference.subtract(const Duration(days: 120)),
    );

    await database.transaction((tx) async {
      await tx.insert(DatabaseConstants.users, {
        'id': organizerId,
        'name': organizer.name,
        'email': organizer.email,
        'role': organizer.role,
        'created_at': organizer.createdAt.toIso8601String(),
      });
      await tx.insert(DatabaseConstants.events, {
        'id': eventId,
        'organizer_id': organizerId,
        'title': 'فعالية مقياس SQLite',
        'description': 'جلسات قادمة لقياس QR والتوصيات المحلية.',
        'starts_at': reference
            .subtract(const Duration(hours: 1))
            .toIso8601String(),
        'ends_at': currentEventEnd.toIso8601String(),
        'registration_closes_at': reference
            .subtract(const Duration(minutes: 10))
            .toIso8601String(),
        'location': 'مختبر القياس',
        'capacity': participantCount + 50,
        'registered_count': participantCount,
        'status': 'active',
        'is_published': 1,
        'created_at': organizer.createdAt.toIso8601String(),
      });
      if (historicalSessionCount > 0) {
        await tx.insert(DatabaseConstants.events, {
          'id': historyEventId,
          'organizer_id': organizerId,
          'title': 'فعالية تاريخية لمقياس التوصيات',
          'description': 'جلسات منتهية حضرها المستخدمون وقيّموها.',
          'starts_at': historyStart.toIso8601String(),
          'ends_at': historyEnd.toIso8601String(),
          'registration_closes_at': historyStart
              .subtract(const Duration(days: 1))
              .toIso8601String(),
          'location': 'مختبر القياس السابق',
          'capacity': participantCount + 50,
          'registered_count': participantCount,
          'status': 'completed',
          'is_published': 1,
          'created_at': organizer.createdAt.toIso8601String(),
        });
      }

      for (var sessionIndex = 0; sessionIndex < sessionCount; sessionIndex++) {
        final historical = sessionIndex < historicalSessionCount;
        final sessionStart = historical
            ? historyStart.add(Duration(days: sessionIndex + 1))
            : reference
                  .add(sessionStartOffset)
                  .add(Duration(hours: sessionIndex - historicalSessionCount));
        await tx.insert(DatabaseConstants.sessions, {
          'id': '$namespace-session-$sessionIndex',
          'event_id': historical ? historyEventId : eventId,
          'room_id': null,
          'speaker_id': null,
          'title': 'جلسة موضوع ${sessionIndex % 8} رقم $sessionIndex',
          'description': 'مسار تجريبي لتقييم المحاور والتوصيات المحلية.',
          'starts_at': sessionStart.toIso8601String(),
          'ends_at': sessionStart
              .add(const Duration(hours: 1))
              .toIso8601String(),
          'max_attendees': null,
        });
      }

      const participantBatchSize = 100;
      for (
        var participantStart = 0;
        participantStart < participantCount;
        participantStart += participantBatchSize
      ) {
        final participantBatch = tx.batch();
        final participantEnd = participantStart + participantBatchSize;
        final batchParticipantCount = participantEnd > participantCount
            ? participantCount
            : participantEnd;
        for (
          var participantIndex = participantStart;
          participantIndex < batchParticipantCount;
          participantIndex++
        ) {
          final userId = '$namespace-user-$participantIndex';
          final registrationId = '$namespace-registration-$participantIndex';
          final ticketId = '$namespace-ticket-$participantIndex';
          final registeredAt = reference
              .subtract(const Duration(days: 30))
              .add(Duration(seconds: participantIndex));
          participantBatch.insert(DatabaseConstants.users, {
            'id': userId,
            'name': 'مشارك $participantIndex',
            'email': '$userId@example.test',
            'role': 'participant',
            'created_at': registeredAt.toIso8601String(),
          });
          participantBatch.insert(DatabaseConstants.registrations, {
            'id': registrationId,
            'event_id': eventId,
            'user_id': userId,
            'created_at': registeredAt.toIso8601String(),
          });
          participantBatch.insert(DatabaseConstants.tickets, {
            'id': ticketId,
            'registration_id': registrationId,
            'qr_nonce': '$namespace-nonce-$participantIndex',
            'issued_at': registeredAt.toIso8601String(),
            'status': ticketStatus,
          });

          var attendanceTicketId = ticketId;
          if (historicalSessionCount > 0) {
            final historyRegistrationId =
                '$namespace-history-registration-$participantIndex';
            attendanceTicketId = '$namespace-history-ticket-$participantIndex';
            final historyRegisteredAt = historyStart
                .subtract(const Duration(days: 7))
                .add(Duration(seconds: participantIndex));
            participantBatch.insert(DatabaseConstants.registrations, {
              'id': historyRegistrationId,
              'event_id': historyEventId,
              'user_id': userId,
              'created_at': historyRegisteredAt.toIso8601String(),
            });
            participantBatch.insert(DatabaseConstants.tickets, {
              'id': attendanceTicketId,
              'registration_id': historyRegistrationId,
              'qr_nonce': '$namespace-history-nonce-$participantIndex',
              'issued_at': historyRegisteredAt.toIso8601String(),
              'status': 'used',
            });
          }

          final firstSessionIndex = participantIndex % ratingPoolSize;
          for (var offset = 0; offset < sessionsPerParticipant; offset++) {
            final sessionIndex = (firstSessionIndex + offset) % ratingPoolSize;
            final sessionStart = historicalSessionCount > 0
                ? historyStart.add(Duration(days: sessionIndex + 1))
                : reference
                      .add(sessionStartOffset)
                      .add(Duration(hours: sessionIndex));
            participantBatch.insert(DatabaseConstants.attendance, {
              'id': '$namespace-attendance-$participantIndex-$offset',
              'ticket_id': attendanceTicketId,
              'session_id': '$namespace-session-$sessionIndex',
              'checked_in_at': sessionStart
                  .add(const Duration(minutes: 30))
                  .toIso8601String(),
            });
          }
          for (
            var ratingIndex = 0;
            ratingIndex < ratingsPerParticipant;
            ratingIndex++
          ) {
            final sessionIndex =
                (firstSessionIndex + ratingIndex) % ratingPoolSize;
            final sessionStart = historicalSessionCount > 0
                ? historyStart.add(Duration(days: sessionIndex + 1))
                : reference
                      .add(sessionStartOffset)
                      .add(Duration(hours: sessionIndex));
            participantBatch.insert(DatabaseConstants.sessionRatings, {
              'id': '$namespace-rating-$participantIndex-$ratingIndex',
              'user_id': userId,
              'session_id': '$namespace-session-$sessionIndex',
              'stars': (participantIndex + ratingIndex) % 5 + 1,
              'rated_at': sessionStart
                  .add(const Duration(hours: 2))
                  .toIso8601String(),
            });
          }
        }
        await participantBatch.commit(noResult: true);
      }
    });

    return OrganizerScaleFixture(
      organizer: organizer,
      eventId: eventId,
      participantCount: participantCount,
      sessionCount: sessionCount,
      sessionsPerParticipant: sessionsPerParticipant,
      ratingsPerParticipant: ratingsPerParticipant,
      historicalSessionCount: historicalSessionCount,
      namespace: namespace,
    );
  }
}
