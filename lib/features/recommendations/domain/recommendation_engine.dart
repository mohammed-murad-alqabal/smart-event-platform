import 'dart:math' as math;

import '../../program/domain/entities/session.dart';

/// On-device recommender. Rating profiles are consumed in memory only and are
/// never uploaded by this engine. When no peer profiles exist, content-based
/// similarity to the participant's own ratings and saved sessions is used.
abstract final class RecommendationEngine {
  static const _stopWords = <String>{
    'في',
    'من',
    'على',
    'عن',
    'الى',
    'إلى',
    'مع',
    'هذا',
    'هذه',
    'ذلك',
    'التي',
    'الذي',
    'the',
    'and',
    'for',
    'with',
    'from',
    'into',
  };

  static List<Session> rank({
    required List<Session> sessions,
    required String userId,
    required Map<String, Map<String, double>> ratingsByUser,
    required Set<String> savedSessionIds,
    required Map<String, Set<String>> topicsBySession,
    DateTime? now,
    int limit = 5,
  }) {
    if (limit <= 0) return const [];
    final currentTime = (now ?? DateTime.now()).toUtc();
    final personalRatings = ratingsByUser[userId] ?? const <String, double>{};
    final candidates = sessions.where((session) {
      return session.startsAt.toUtc().isAfter(currentTime) &&
          !personalRatings.containsKey(session.id);
    }).toList();

    final similarities = <String, double>{};
    for (final entry in ratingsByUser.entries) {
      if (entry.key == userId) continue;
      final similarity = pearsonCorrelation(personalRatings, entry.value);
      if (similarity != null && similarity > 0) {
        similarities[entry.key] = similarity;
      }
    }

    candidates.sort((a, b) {
      final scoreComparison =
          _score(
            b,
            personalRatings: personalRatings,
            savedSessionIds: savedSessionIds,
            topicsBySession: topicsBySession,
            ratingsByUser: ratingsByUser,
            neighborSimilarities: similarities,
          ).compareTo(
            _score(
              a,
              personalRatings: personalRatings,
              savedSessionIds: savedSessionIds,
              topicsBySession: topicsBySession,
              ratingsByUser: ratingsByUser,
              neighborSimilarities: similarities,
            ),
          );
      if (scoreComparison != 0) return scoreComparison;
      final startComparison = a.startsAt.compareTo(b.startsAt);
      if (startComparison != 0) return startComparison;
      return a.id.compareTo(b.id);
    });
    return candidates.take(limit).toList(growable: false);
  }

  /// Pearson correlation on co-rated session IDs. Returns null when there is
  /// insufficient overlap or either vector has zero variance.
  static double? pearsonCorrelation(
    Map<String, double> first,
    Map<String, double> second, {
    int minimumOverlap = 3,
  }) {
    final commonIds = first.keys.where(second.containsKey).toList();
    if (commonIds.length < minimumOverlap) return null;

    final firstMean = _mean(commonIds.map((id) => first[id]!));
    final secondMean = _mean(commonIds.map((id) => second[id]!));
    var covariance = 0.0;
    var firstVariance = 0.0;
    var secondVariance = 0.0;
    for (final id in commonIds) {
      final firstDelta = first[id]! - firstMean;
      final secondDelta = second[id]! - secondMean;
      covariance += firstDelta * secondDelta;
      firstVariance += firstDelta * firstDelta;
      secondVariance += secondDelta * secondDelta;
    }
    if (firstVariance == 0 || secondVariance == 0) return null;
    return (covariance / math.sqrt(firstVariance * secondVariance))
        .clamp(-1.0, 1.0)
        .toDouble();
  }

  /// Jaccard similarity after normalizing Arabic/English topic tokens.
  static double topicSimilarity(
    Iterable<String> first,
    Iterable<String> second,
  ) => _jaccard(first.toSet(), second.toSet());

  static double _score(
    Session candidate, {
    required Map<String, double> personalRatings,
    required Set<String> savedSessionIds,
    required Map<String, Set<String>> topicsBySession,
    required Map<String, Map<String, double>> ratingsByUser,
    required Map<String, double> neighborSimilarities,
  }) {
    final collaborative = _collaborativePrediction(
      candidate.id,
      personalRatings: personalRatings,
      ratingsByUser: ratingsByUser,
      neighborSimilarities: neighborSimilarities,
    );
    final contentAffinity = _contentAffinity(
      candidate.id,
      personalRatings: personalRatings,
      savedSessionIds: savedSessionIds,
      topicsBySession: topicsBySession,
    );
    final savedBonus = savedSessionIds.contains(candidate.id) ? 0.75 : 0.0;

    // Pearson predictions are the strongest signal when local peer data exists.
    // Otherwise the score is entirely personal/content-based and chronological
    // order breaks ties, rather than manufacturing population statistics.
    return (collaborative ?? 0) * 2 + contentAffinity * 2 + savedBonus;
  }

  static double? _collaborativePrediction(
    String candidateId, {
    required Map<String, double> personalRatings,
    required Map<String, Map<String, double>> ratingsByUser,
    required Map<String, double> neighborSimilarities,
  }) {
    if (personalRatings.isEmpty || neighborSimilarities.isEmpty) return null;
    var weightedDeviation = 0.0;
    var totalSimilarity = 0.0;
    for (final entry in neighborSimilarities.entries) {
      final peerRatings = ratingsByUser[entry.key]!;
      final peerRating = peerRatings[candidateId];
      if (peerRating == null) continue;
      final peerMean = _mean(peerRatings.values);
      weightedDeviation += entry.value * (peerRating - peerMean);
      totalSimilarity += entry.value;
    }
    if (totalSimilarity == 0) return null;
    final personalMean = _mean(personalRatings.values);
    return (personalMean + weightedDeviation / totalSimilarity)
        .clamp(1.0, 5.0)
        .toDouble();
  }

  static double _contentAffinity(
    String candidateId, {
    required Map<String, double> personalRatings,
    required Set<String> savedSessionIds,
    required Map<String, Set<String>> topicsBySession,
  }) {
    final candidateTopics = topicsBySession[candidateId] ?? const <String>{};
    if (candidateTopics.isEmpty) return 0;

    var weightedAffinity = 0.0;
    var totalWeight = 0.0;
    for (final entry in personalRatings.entries) {
      final priorTopics = topicsBySession[entry.key] ?? const <String>{};
      final similarity = _jaccard(candidateTopics, priorTopics);
      if (similarity == 0) continue;
      final preference = entry.value - 3.0;
      weightedAffinity += similarity * preference;
      totalWeight += similarity;
    }
    for (final savedId in savedSessionIds) {
      if (personalRatings.containsKey(savedId)) continue;
      final savedTopics = topicsBySession[savedId] ?? const <String>{};
      final similarity = _jaccard(candidateTopics, savedTopics);
      if (similarity == 0) continue;
      weightedAffinity += similarity * 1.0;
      totalWeight += similarity;
    }
    return totalWeight == 0 ? 0 : weightedAffinity / totalWeight;
  }

  static double _jaccard(Set<String> first, Set<String> second) {
    final firstTokens = _tokens(first);
    final secondTokens = _tokens(second);
    if (firstTokens.isEmpty || secondTokens.isEmpty) return 0;
    final intersection = firstTokens.intersection(secondTokens).length;
    if (intersection == 0) return 0;
    return intersection / firstTokens.union(secondTokens).length;
  }

  static Set<String> _tokens(Iterable<String> phrases) {
    final tokens = <String>{};
    for (final phrase in phrases) {
      final normalized = phrase
          .toLowerCase()
          .replaceAll(RegExp('[\\u064B-\\u065F\\u0670\\u0640]'), '')
          .replaceAll(RegExp('[أإآٱ]'), 'ا')
          .replaceAll('ى', 'ي');
      for (final token
          in normalized
              .split(RegExp('[^a-z0-9\\u0600-\\u06FF]+'))
              .where((value) => value.length > 1)) {
        if (!_stopWords.contains(token)) tokens.add(token);
      }
    }
    return tokens;
  }

  static double _mean(Iterable<double> values) {
    var sum = 0.0;
    var count = 0;
    for (final value in values) {
      sum += value;
      count++;
    }
    return count == 0 ? 0 : sum / count;
  }
}
