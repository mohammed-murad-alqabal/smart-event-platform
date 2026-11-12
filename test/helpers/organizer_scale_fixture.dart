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
  });

  final User organizer;
  final String eventId;
  final int participantCount;
  final int sessionCount;
  final int sessionsPerParticipant;

  int get expectedCheckIns => participantCount * sessionsPerParticipant;

  static Future<OrganizerScaleFixture> seed(
    LocalDatabase database, {
    int participantCount = 500,
    int sessionCount = 50,
    int sessionsPerParticipant = 10,
    String namespace = 'scale',
  }) async {
    final organizerId = '$namespace-organizer';
    final eventId = '$namespace-event';
    final organizer = User(
      id: organizerId,
      name: 'منظم القياس',
      email: '$organizerId@example.test',
      role: 'organizer',
      createdAt: DateTime.utc(2026, 1, 1),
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
        'description': '',
        'starts_at': '2026-05-01T09:00:00.000Z',
        'ends_at': '2026-05-01T17:00:00.000Z',
        'registration_closes_at': '2026-04-30T23:59:00.000Z',
        'location': 'مختبر القياس',
        'capacity': participantCount + 50,
        'registered_count': participantCount,
        'status': 'active',
        'created_at': '2026-01-01T00:00:00.000Z',
      });

      for (var sessionIndex = 0; sessionIndex < sessionCount; sessionIndex++) {
        await tx.insert(DatabaseConstants.sessions, {
          'id': '$namespace-session-$sessionIndex',
          'event_id': eventId,
          'room_id': null,
          'speaker_id': null,
          'title': 'جلسة $sessionIndex',
          'description': '',
          'starts_at': '2026-05-01T09:00:00.000Z',
          'ends_at': '2026-05-01T10:00:00.000Z',
          'max_attendees': null,
        });
      }

      for (
        var participantIndex = 0;
        participantIndex < participantCount;
        participantIndex++
      ) {
        final userId = '$namespace-user-$participantIndex';
        final registrationId = '$namespace-registration-$participantIndex';
        final ticketId = '$namespace-ticket-$participantIndex';
        final registeredAt = DateTime.utc(
          2026,
          4,
          1,
        ).add(Duration(seconds: participantIndex));
        await tx.insert(DatabaseConstants.users, {
          'id': userId,
          'name': 'مشارك $participantIndex',
          'email': '$userId@example.test',
          'role': 'participant',
          'created_at': registeredAt.toIso8601String(),
        });
        await tx.insert(DatabaseConstants.registrations, {
          'id': registrationId,
          'event_id': eventId,
          'user_id': userId,
          'created_at': registeredAt.toIso8601String(),
        });
        await tx.insert(DatabaseConstants.tickets, {
          'id': ticketId,
          'registration_id': registrationId,
          'qr_nonce': '$namespace-nonce-$participantIndex',
          'issued_at': '2026-04-01T00:00:00.000Z',
          'status': 'used',
        });

        final firstSessionIndex = participantIndex % sessionCount;
        for (var offset = 0; offset < sessionsPerParticipant; offset++) {
          final sessionIndex = (firstSessionIndex + offset) % sessionCount;
          await tx.insert(DatabaseConstants.attendance, {
            'id': '$namespace-attendance-$participantIndex-$offset',
            'ticket_id': ticketId,
            'session_id': '$namespace-session-$sessionIndex',
            'checked_in_at': '2026-05-01T10:00:00.000Z',
          });
        }
        await tx.insert(DatabaseConstants.sessionRatings, {
          'id': '$namespace-rating-$participantIndex',
          'user_id': userId,
          'session_id': '$namespace-session-$firstSessionIndex',
          'stars': participantIndex % 5 + 1,
          'rated_at': '2026-05-01T12:00:00.000Z',
        });
      }
    });

    return OrganizerScaleFixture(
      organizer: organizer,
      eventId: eventId,
      participantCount: participantCount,
      sessionCount: sessionCount,
      sessionsPerParticipant: sessionsPerParticipant,
    );
  }
}
