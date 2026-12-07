final class RegistrationModel {
  const RegistrationModel({
    required this.id,
    required this.eventId,
    required this.userId,
    required this.createdAt,
  });
  final String id;
  final String eventId;
  final String userId;
  final DateTime createdAt;

  factory RegistrationModel.fromMap(Map<String, Object?> map) =>
      RegistrationModel(
        id: map['id']! as String,
        eventId: map['event_id']! as String,
        userId: map['user_id']! as String,
        createdAt: DateTime.parse(map['created_at']! as String),
      );
  Map<String, Object?> toMap() => {
    'id': id,
    'event_id': eventId,
    'user_id': userId,
    'created_at': createdAt.toIso8601String(),
  };
}
