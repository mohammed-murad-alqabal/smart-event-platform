class ReportFilter {
  const ReportFilter({this.eventId, this.from, this.to, this.status = 'all'});
  final String? eventId;
  final DateTime? from;
  final DateTime? to;
  final String status;

  @override
  bool operator ==(Object other) =>
      other is ReportFilter &&
      other.eventId == eventId &&
      other.from == from &&
      other.to == to &&
      other.status == status;

  @override
  int get hashCode => Object.hash(eventId, from, to, status);
}

class ReportAttendee {
  const ReportAttendee({
    required this.name,
    required this.email,
    required this.eventTitle,
    required this.registeredAt,
    required this.ticketStatus,
    required this.attendedSessions,
  });
  final String name;
  final String email;
  final String eventTitle;
  final DateTime registeredAt;
  final String ticketStatus;
  final int attendedSessions;

  bool get attended => attendedSessions > 0;
}

class ReportEventRow {
  const ReportEventRow({
    required this.eventId,
    required this.title,
    required this.status,
    required this.startsAt,
    required this.capacity,
    required this.registrations,
    required this.attendedParticipants,
    required this.checkIns,
  });
  final String eventId;
  final String title;
  final String status;
  final DateTime startsAt;
  final int capacity;
  final int registrations;
  final int attendedParticipants;
  final int checkIns;

  double get attendanceRate => registrations == 0 ? 0 : attendedParticipants / registrations;
  int get remainingCapacity => capacity - registrations;
}

class LocalEventReport {
  const LocalEventReport({
    required this.eventId,
    required this.eventTitle,
    required this.status,
    required this.startsAt,
    required this.capacity,
    required this.sessionCount,
    required this.registrationCount,
    required this.attendedParticipantCount,
    required this.attendanceCheckInCount,
    required this.averageRating,
    required this.ratingCount,
    required this.attendees,
  });
  final String eventId;
  final String eventTitle;
  final String status;
  final DateTime startsAt;
  final int capacity;
  final int sessionCount;
  final int registrationCount;
  final int attendedParticipantCount;
  final int attendanceCheckInCount;
  final double averageRating;
  final int ratingCount;
  final List<ReportAttendee> attendees;

  double get attendanceRate => registrationCount == 0 ? 0 : attendedParticipantCount / registrationCount;
  int get remainingCapacity => capacity - registrationCount;

  Map<String, Object?> summaryMap() => {
        'event_id': eventId,
        'event_title': eventTitle,
        'status': status,
        'starts_at': startsAt.toIso8601String(),
        'capacity': capacity,
        'sessions': sessionCount,
        'registrations': registrationCount,
        'attended_participants': attendedParticipantCount,
        'attendance_check_ins': attendanceCheckInCount,
        'attendance_rate': attendanceRate,
        'average_rating': averageRating,
        'rating_count': ratingCount,
        'remaining_capacity': remainingCapacity,
      };
}

class LocalReportsSummary {
  const LocalReportsSummary({required this.events, required this.generatedAt});
  final List<ReportEventRow> events;
  final DateTime generatedAt;

  int get totalEvents => events.length;
  int get totalRegistrations => events.fold(0, (sum, event) => sum + event.registrations);
  int get totalAttendedParticipants => events.fold(0, (sum, event) => sum + event.attendedParticipants);
  int get totalCheckIns => events.fold(0, (sum, event) => sum + event.checkIns);
  double get attendanceRate => totalRegistrations == 0 ? 0 : totalAttendedParticipants / totalRegistrations;
}
