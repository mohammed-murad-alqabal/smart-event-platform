import 'package:flutter_test/flutter_test.dart';

import '../../../lib/features/program/domain/entities/session.dart';
import '../../../lib/features/recommendations/domain/recommendation_engine.dart';

void main() {
  final now = DateTime.utc(2026, 1, 1);
  final sessions = [
    Session(
      id: 'a',
      eventId: 'e',
      title: 'أ',
      description: '',
      startsAt: now.add(const Duration(days: 3)),
      endsAt: now.add(const Duration(days: 3, hours: 1)),
    ),
    Session(
      id: 'b',
      eventId: 'e',
      title: 'ب',
      description: '',
      startsAt: now.add(const Duration(days: 1)),
      endsAt: now.add(const Duration(days: 1, hours: 1)),
    ),
    Session(
      id: 'c',
      eventId: 'e',
      title: 'ج',
      description: '',
      startsAt: now.subtract(const Duration(days: 1)),
      endsAt: now,
    ),
  ];

  test(
    'ترتب الجلسات المحفوظة وذات التقييم الأعلى وتستبعد المقيمة والمنتهية',
    () {
      final result = RecommendationEngine.rank(
        sessions: sessions,
        ratedSessionIds: {'a'},
        savedSessionIds: {'b'},
        averageRatings: {'b': 4},
        now: now,
      );
      expect(result.map((session) => session.id), ['b']);
    },
  );

  test('تلتزم بحد خمس توصيات أو العدد المتاح', () {
    final result = RecommendationEngine.rank(
      sessions: sessions,
      ratedSessionIds: {},
      savedSessionIds: {},
      averageRatings: {},
      now: now,
      limit: 5,
    );
    expect(result, hasLength(2));
  });
}
