class Attendance {
  const Attendance({
    required this.id,
    required this.ticketId,
    required this.sessionId,
    required this.checkedInAt,
  });
  final String id;
  final String ticketId;
  final String sessionId;
  final DateTime checkedInAt;
}
