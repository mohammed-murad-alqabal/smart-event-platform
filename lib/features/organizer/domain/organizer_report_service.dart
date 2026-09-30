import '../../auth/domain/entities/user.dart';
import 'organizer_management_service.dart';

final class OrganizerEventReport {
  const OrganizerEventReport({
    required this.eventId,
    required this.eventTitle,
    required this.sessionCount,
    required this.registrationCount,
    required this.attendedParticipantCount,
    required this.attendanceCheckInCount,
    required this.attendees,
  });

  final String eventId;
  final String eventTitle;
  final int sessionCount;
  final int registrationCount;
  final int attendedParticipantCount;
  final int attendanceCheckInCount;
  final List<OrganizerAttendee> attendees;

  double get attendanceRate =>
      registrationCount == 0 ? 0 : attendedParticipantCount / registrationCount;

  String attendeesCsv() {
    final rows = <List<String>>[
      [
        'name',
        'email',
        'event',
        'registered_at',
        'ticket_status',
        'attended_sessions',
      ],
      ...attendees.map(
        (attendee) => [
          attendee.name,
          attendee.email,
          attendee.eventTitle,
          attendee.registeredAt.toIso8601String(),
          attendee.ticketStatus ?? 'missing',
          '${attendee.attendedSessions}',
        ],
      ),
    ];
    return rows.map((row) => row.map(_escape).join(',')).join('\n');
  }

  String summaryCsv() => [
    ['metric', 'value'].map(_escape).join(','),
    ["event_title", eventTitle].map(_escape).join(','),
    ['sessions', '$sessionCount'].map(_escape).join(','),
    ['registrations', '$registrationCount'].map(_escape).join(','),
    [
      'attended_participants',
      '$attendedParticipantCount',
    ].map(_escape).join(','),
    ['attendance_check_ins', '$attendanceCheckInCount'].map(_escape).join(','),
    [
      'attendance_rate',
      attendanceRate.toStringAsFixed(4),
    ].map(_escape).join(','),
  ].join('\n');

  static String _escape(String value) {
    final escaped = value.replaceAll('"', '""');
    return '"$escaped"';
  }
}

final class OrganizerReportService {
  const OrganizerReportService(this.management);

  final OrganizerManagementService management;

  Future<OrganizerEventReport> eventReport({
    required User actor,
    required String eventId,
  }) async {
    final events = await management.listEvents(actor);
    final event = events.where((item) => item.id == eventId).firstOrNull;
    if (event == null) {
      throw const OrganizerCrudFailure(
        'لا تملك صلاحية إنشاء تقرير لهذه الفعالية.',
      );
    }
    final attendees = await management.listAttendees(
      actor: actor,
      eventId: eventId,
    );
    final sessions = await management.listSessions(
      actor: actor,
      eventId: eventId,
    );
    final checkIns = attendees.fold<int>(
      0,
      (total, attendee) => total + attendee.attendedSessions,
    );
    return OrganizerEventReport(
      eventId: event.id,
      eventTitle: event.title,
      sessionCount: sessions.length,
      registrationCount: attendees.length,
      attendedParticipantCount: attendees
          .where((item) => item.hasAttended)
          .length,
      attendanceCheckInCount: checkIns,
      attendees: attendees,
    );
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
