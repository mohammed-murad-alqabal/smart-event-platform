import '../../auth/domain/entities/user.dart';
import '../../events/domain/entities/event.dart';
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
      ['report_summary', 'value'],
      ['event_title', eventTitle],
      ['sessions', '$sessionCount'],
      ['registrations', '$registrationCount'],
      ['attended_participants', '$attendedParticipantCount'],
      ['attendance_check_ins', '$attendanceCheckInCount'],
      ['attendance_rate', attendanceRate.toStringAsFixed(4)],
      [],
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
    ['event_title', eventTitle].map(_escape).join(','),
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

final class OrganizerReportFilter {
  const OrganizerReportFilter({
    required this.eventId,
    this.from,
    this.to,
    this.ticketStatus = 'all',
  });

  final String eventId;
  final DateTime? from;
  final DateTime? to;
  final String ticketStatus;
}

final class OrganizerOperationalSummary {
  const OrganizerOperationalSummary({
    required this.totalEvents,
    required this.upcomingEvents,
    required this.totalRegistrations,
    required this.totalCheckIns,
    required this.lowCapacityEvents,
  });

  final int totalEvents;
  final List<Event> upcomingEvents;
  final int totalRegistrations;
  final int totalCheckIns;
  final List<Event> lowCapacityEvents;
}

final class OrganizerReportService {
  const OrganizerReportService(this.management);

  final OrganizerManagementService management;

  Future<OrganizerEventReport> eventReport({
    required User actor,
    required String eventId,
    DateTime? from,
    DateTime? to,
    String ticketStatus = 'all',
  }) async {
    final events = await management.listEvents(actor);
    final event = events.where((item) => item.id == eventId).firstOrNull;
    if (event == null) {
      throw const OrganizerCrudFailure(
        'لا تملك صلاحية إنشاء تقرير لهذه الفعالية.',
      );
    }
    final allAttendees = await management.listAttendees(
      actor: actor,
      eventId: eventId,
    );
    final attendees = allAttendees.where((attendee) {
      final afterFrom = from == null || !attendee.registeredAt.isBefore(from);
      final beforeTo = to == null || attendee.registeredAt.isBefore(to);
      final statusMatches =
          ticketStatus == 'all' || attendee.ticketStatus == ticketStatus;
      return afterFrom && beforeTo && statusMatches;
    }).toList();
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

  Future<OrganizerOperationalSummary> operationalSummary({
    required User actor,
    DateTime? now,
  }) async {
    final current = now ?? DateTime.now().toUtc();
    final events = await management.listEvents(actor);
    final attendees = await management.listAttendees(actor: actor);
    final upcoming = events
        .where(
          (event) =>
              event.startsAt.isAfter(current) && event.status == 'active',
        )
        .toList();
    final registrationsByEvent = <String, int>{};
    final checkIns = attendees.fold<int>(0, (total, attendee) {
      registrationsByEvent[attendee.eventId] =
          (registrationsByEvent[attendee.eventId] ?? 0) + 1;
      return total + attendee.attendedSessions;
    });
    final lowCapacity = events.where((event) {
      final registrations = registrationsByEvent[event.id] ?? 0;
      final remaining = event.capacity - registrations;
      return event.status == 'active' && remaining <= 5;
    }).toList();
    return OrganizerOperationalSummary(
      totalEvents: events.length,
      upcomingEvents: upcoming,
      totalRegistrations: attendees.length,
      totalCheckIns: checkIns,
      lowCapacityEvents: lowCapacity,
    );
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
