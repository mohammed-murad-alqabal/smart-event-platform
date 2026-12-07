import '../../domain/entities/speaker.dart';

final class SpeakerModel extends Speaker {
  const SpeakerModel({
    required super.id,
    required super.eventId,
    required super.name,
    required super.bio,
  });

  factory SpeakerModel.fromMap(Map<String, Object?> map) => SpeakerModel(
    id: map['id']! as String,
    eventId: map['event_id']! as String,
    name: map['name']! as String,
    bio: map['bio']! as String,
  );

  factory SpeakerModel.fromEntity(Speaker value) => SpeakerModel(
    id: value.id,
    eventId: value.eventId,
    name: value.name,
    bio: value.bio,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'event_id': eventId,
    'name': name,
    'bio': bio,
  };
}
