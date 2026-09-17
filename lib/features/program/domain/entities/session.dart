final class Session {
  const Session({
    required this.id,
    required this.eventId,
    this.roomId,
    this.speakerId,
    required this.title,
    required this.description,
    required this.startsAt,
    required this.endsAt,
    this.maxAttendees,
  });

  final String id;
  final String eventId;
  final String? roomId;
  final String? speakerId;
  final String title;
  final String description;
  final DateTime startsAt;
  final DateTime endsAt;
  final int? maxAttendees;
}
