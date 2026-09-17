import '../../domain/entities/session.dart';

final class SessionModel extends Session {
  const SessionModel({required super.id, required super.eventId, super.roomId, super.speakerId, required super.title, required super.description, required super.startsAt, required super.endsAt, super.maxAttendees});

  factory SessionModel.fromMap(Map<String, Object?> map) => SessionModel(
    id: map['id']! as String, eventId: map['event_id']! as String, roomId: map['room_id'] as String?, speakerId: map['speaker_id'] as String?,
    title: map['title']! as String, description: map['description']! as String, startsAt: DateTime.parse(map['starts_at']! as String), endsAt: DateTime.parse(map['ends_at']! as String), maxAttendees: map['max_attendees'] as int?,
  );

  Map<String, Object?> toMap() => {'id': id, 'event_id': eventId, 'room_id': roomId, 'speaker_id': speakerId, 'title': title, 'description': description, 'starts_at': startsAt.toIso8601String(), 'ends_at': endsAt.toIso8601String(), 'max_attendees': maxAttendees};
}
