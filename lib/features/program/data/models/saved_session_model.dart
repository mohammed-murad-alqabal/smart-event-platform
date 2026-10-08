import '../../domain/entities/saved_session.dart';

final class SavedSessionModel extends SavedSession {
  const SavedSessionModel({
    required super.id,
    required super.userId,
    required super.sessionId,
    required super.savedAt,
  });

  factory SavedSessionModel.fromMap(Map<String, Object?> map) =>
      SavedSessionModel(
        id: map['id']! as String,
        userId: map['user_id']! as String,
        sessionId: map['session_id']! as String,
        savedAt: DateTime.parse(map['saved_at']! as String),
      );

  factory SavedSessionModel.fromEntity(SavedSession entity) =>
      SavedSessionModel(
        id: entity.id,
        userId: entity.userId,
        sessionId: entity.sessionId,
        savedAt: entity.savedAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'user_id': userId,
        'session_id': sessionId,
        'saved_at': savedAt.toIso8601String(),
      };
}
