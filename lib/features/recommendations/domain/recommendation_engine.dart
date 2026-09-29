import '../../program/domain/entities/session.dart';

/// يرتب الجلسات محلياً دون إرسال بيانات المستخدم إلى أي خدمة خارجية.
abstract final class RecommendationEngine {
  static List<Session> rank({
    required List<Session> sessions,
    required Set<String> ratedSessionIds,
    required Set<String> savedSessionIds,
    required Map<String, double> averageRatings,
    DateTime? now,
    int limit = 5,
  }) {
    final currentTime = now ?? DateTime.now().toUtc();
    final candidates = sessions.where((session) {
      return session.startsAt.isAfter(currentTime) &&
          !ratedSessionIds.contains(session.id);
    }).toList();

    candidates.sort((a, b) {
      final scoreComparison = _score(
        b,
        savedSessionIds,
        averageRatings,
      ).compareTo(_score(a, savedSessionIds, averageRatings));
      if (scoreComparison != 0) return scoreComparison;
      return a.startsAt.compareTo(b.startsAt);
    });
    return candidates.take(limit).toList(growable: false);
  }

  static double _score(
    Session session,
    Set<String> savedSessionIds,
    Map<String, double> averageRatings,
  ) {
    final ratingScore = (averageRatings[session.id] ?? 0) * 2;
    final savedScore = savedSessionIds.contains(session.id) ? 3 : 0;
    return ratingScore + savedScore;
  }
}
