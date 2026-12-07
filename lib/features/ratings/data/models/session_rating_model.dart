final class SessionRatingModel {
  const SessionRatingModel({
    required this.id,
    required this.userId,
    required this.sessionId,
    required this.stars,
    required this.ratedAt,
  });
  final String id;
  final String userId;
  final String sessionId;
  final int stars;
  final DateTime ratedAt;

  factory SessionRatingModel.fromMap(Map<String, Object?> map) =>
      SessionRatingModel(
        id: map['id']! as String,
        userId: map['user_id']! as String,
        sessionId: map['session_id']! as String,
        stars: map['stars']! as int,
        ratedAt: DateTime.parse(map['rated_at']! as String),
      );
  Map<String, Object?> toMap() => {
    'id': id,
    'user_id': userId,
    'session_id': sessionId,
    'stars': stars,
    'rated_at': ratedAt.toIso8601String(),
  };
}
