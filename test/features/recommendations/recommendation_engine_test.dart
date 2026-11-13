import 'package:flutter_test/flutter_test.dart';

import '../../../lib/features/program/domain/entities/session.dart';
import '../../../lib/features/recommendations/domain/recommendation_engine.dart';

void main() {
  final now = DateTime.utc(2026, 1, 1);

  Session session(String id, {int days = 2}) => Session(
    id: id,
    eventId: 'event-$id',
    title: id,
    description: '',
    startsAt: now.add(Duration(days: days)),
    endsAt: now.add(Duration(days: days, hours: 1)),
  );

  Map<String, Set<String>> eligibleIdsFor(
    Map<String, Map<String, double>> ratingsByUser,
  ) => {
    for (final entry in ratingsByUser.entries)
      entry.key: entry.value.keys.toSet(),
  };

  test(
    'يحسب Pearson موجباً وسالباً ويرفض تداخلاً أقل من ثلاثة أو تبايناً صفرياً',
    () {
      expect(
        RecommendationEngine.pearsonCorrelation(
          {'a': 1.0, 'b': 2.0, 'c': 3.0},
          {'a': 2.0, 'b': 4.0, 'c': 6.0},
        ),
        closeTo(1, 1e-9),
      );
      expect(
        RecommendationEngine.pearsonCorrelation(
          {'a': 1.0, 'b': 2.0, 'c': 3.0},
          {'a': 6.0, 'b': 4.0, 'c': 2.0},
        ),
        closeTo(-1, 1e-9),
      );
      expect(
        RecommendationEngine.pearsonCorrelation({'a': 1.0}, {'a': 1.0}),
        isNull,
      );
      expect(
        RecommendationEngine.pearsonCorrelation(
          {'a': 1.0, 'b': 2.0},
          {'a': 1.0, 'b': 2.0},
        ),
        isNull,
        reason:
            'الحد الأدنى ثابت في واجهة المحرك ولا يمكن خفضه إلى تداخل نقطتين.',
      );
      expect(
        RecommendationEngine.pearsonCorrelation(
          {'a': 3.0, 'b': 3.0, 'c': 3.0},
          {'a': 1.0, 'b': 5.0, 'c': 4.0},
        ),
        isNull,
      );
    },
  );

  test('يطبع المحاور العربية بإزالة التشكيل والتطويل وتوحيد الحروف', () {
    expect(
      RecommendationEngine.topicSimilarity(
        {'الـذكاء', 'إِدارة', 'تقنَى'},
        {'الذكاء', 'ادارة', 'تقني'},
      ),
      1,
    );
  });

  test('يتجاهل تقييم الجار المباشر لمرشح قادم حتى لو أدرجه المستدعي خطأً', () {
    final ratingsByUser = {
      'me': {'rated-a': 5.0, 'rated-b': 1.0, 'rated-c': 4.0},
      'similar': {
        'rated-a': 5.0,
        'rated-b': 1.0,
        'rated-c': 4.0,
        'suggested': 5.0,
      },
      'opposite': {
        'rated-a': 1.0,
        'rated-b': 5.0,
        'rated-c': 2.0,
        'other': 5.0,
      },
    };
    final result = RecommendationEngine.rank(
      sessions: [
        session('rated-a', days: -8),
        session('rated-b', days: -7),
        session('rated-c', days: -6),
        session('suggested', days: 5),
        session('other', days: 1),
      ],
      userId: 'me',
      ratingsByUser: ratingsByUser,
      // Deliberately over-inclusive to verify the engine's ended-session guard.
      eligibleRatedSessionIdsByUser: eligibleIdsFor(ratingsByUser),
      savedSessionIds: const {},
      topicsBySession: const {},
      now: now,
    );

    expect(result.first.id, 'other');
    expect(ratingsByUser['similar']!.containsKey('suggested'), isTrue);
    expect(ratingsByUser['opposite']!.containsKey('other'), isTrue);
  });

  test(
    'يستفيد من تقييمات تاريخية مشابهة عند غياب تقييم مباشر للمرشح القادم',
    () {
      final ratingsByUser = {
        'me': {'shared-a': 1.0, 'shared-b': 3.0, 'shared-c': 5.0},
        'peer': {
          'shared-a': 1.0,
          'shared-b': 3.0,
          'shared-c': 5.0,
          'past-ai': 5.0,
          'past-sales': 1.0,
        },
      };
      final result = RecommendationEngine.rank(
        sessions: [
          session('shared-a', days: -9),
          session('shared-b', days: -8),
          session('shared-c', days: -7),
          session('past-ai', days: -6),
          session('past-sales', days: -5),
          session('future-ai'),
          session('future-sales', days: 2),
        ],
        userId: 'me',
        ratingsByUser: ratingsByUser,
        eligibleRatedSessionIdsByUser: eligibleIdsFor(ratingsByUser),
        savedSessionIds: const {},
        topicsBySession: {
          'future-ai': {'الذكاء الاصطناعي'},
          'future-sales': {'التسويق'},
          'past-ai': {'تطبيقات الذكاء الاصطناعي'},
          'past-sales': {'التسويق'},
        },
        now: now,
      );

      expect(result.map((item) => item.id), ['future-ai', 'future-sales']);
      expect(ratingsByUser['peer']!.containsKey('future-ai'), isFalse);
      expect(ratingsByUser['peer']!.containsKey('future-sales'), isFalse);
    },
  );

  test('لا يضيف إشارة Pearson عند غياب تشابه تاريخي مع محاور المرشح', () {
    final ratingsByUser = {
      'me': {'shared-a': 1.0, 'shared-b': 3.0, 'shared-c': 5.0},
      'peer': {'shared-a': 1.0, 'shared-b': 3.0, 'shared-c': 5.0},
    };
    final result = RecommendationEngine.rank(
      sessions: [
        session('shared-a', days: -9),
        session('shared-b', days: -8),
        session('shared-c', days: -7),
        session('later', days: 4),
        session('sooner', days: 1),
      ],
      userId: 'me',
      ratingsByUser: ratingsByUser,
      eligibleRatedSessionIdsByUser: eligibleIdsFor(ratingsByUser),
      savedSessionIds: const {},
      topicsBySession: const {},
      now: now,
    );

    expect(result.map((item) => item.id), ['sooner', 'later']);
  });

  test('لا يستخدم النظير التاريخي الذي لم تسمح به قائمة eligibility', () {
    final result = RecommendationEngine.rank(
      sessions: [
        session('shared-a', days: -9),
        session('shared-b', days: -8),
        session('shared-c', days: -7),
        session('past-ai', days: -6),
        session('future-ai', days: 2),
        session('future-sales', days: 1),
      ],
      userId: 'me',
      ratingsByUser: {
        'me': {'shared-a': 1.0, 'shared-b': 3.0, 'shared-c': 5.0},
        'peer': {
          'shared-a': 1.0,
          'shared-b': 3.0,
          'shared-c': 5.0,
          'past-ai': 5.0,
        },
      },
      eligibleRatedSessionIdsByUser: {
        'me': {'shared-a', 'shared-b', 'shared-c'},
        'peer': {'shared-a', 'shared-b', 'shared-c'},
      },
      savedSessionIds: const {},
      topicsBySession: {
        'future-ai': {'الذكاء الاصطناعي'},
        'future-sales': {'التسويق'},
        'past-ai': {'تطبيقات الذكاء الاصطناعي'},
      },
      now: now,
    );

    expect(result.map((item) => item.id), ['future-sales', 'future-ai']);
  });

  test('يستخدم تشابه المحاور العربية كتوصية شخصية عند غياب ملفات الأقران', () {
    final ratingsByUser = {
      'me': {'rated-topic': 5.0},
    };
    final result = RecommendationEngine.rank(
      sessions: [
        session('rated-topic', days: -4),
        session('ai-topic'),
        session('sports'),
      ],
      userId: 'me',
      ratingsByUser: ratingsByUser,
      eligibleRatedSessionIdsByUser: eligibleIdsFor(ratingsByUser),
      savedSessionIds: const {},
      topicsBySession: {
        'rated-topic': {'الذكاء الاصطناعي وتعلم الآلة'},
        'ai-topic': {'تطبيقات الذكاء الاصطناعي'},
        'sports': {'التسويق الرياضي'},
      },
      now: now,
    );

    expect(result.first.id, 'ai-topic');
  });

  test('يستخدم المحاور المحفوظة كإشارة تفضيل عند غياب التقييمات', () {
    final result = RecommendationEngine.rank(
      sessions: [
        session('saved-topic', days: -1),
        session('similar'),
        session('unrelated'),
      ],
      userId: 'me',
      ratingsByUser: const {},
      eligibleRatedSessionIdsByUser: const {},
      savedSessionIds: {'saved-topic'},
      topicsBySession: {
        'saved-topic': {'أمن المعلومات والشبكات'},
        'similar': {'شبكات الحاسوب وأمن المعلومات'},
        'unrelated': {'الفنون والتصميم'},
      },
      now: now,
    );

    expect(result.first.id, 'similar');
  });

  test('يستبعد الجلسات الماضية ويعيد أفضل خمس بترتيب حتمي', () {
    final sessions = [
      for (var index = 0; index < 7; index++)
        session('future-$index', days: index + 1),
      session('past', days: -1),
    ];
    final ratingsByUser = {
      'me': {'future-1': 5.0},
    };
    final result = RecommendationEngine.rank(
      sessions: sessions,
      userId: 'me',
      ratingsByUser: ratingsByUser,
      eligibleRatedSessionIdsByUser: eligibleIdsFor(ratingsByUser),
      savedSessionIds: const {},
      topicsBySession: const {},
      now: now,
      limit: 5,
    );

    expect(result, hasLength(5));
    expect(result.map((item) => item.id), [
      'future-0',
      'future-1',
      'future-2',
      'future-3',
      'future-4',
    ]);
  });

  test('يعود إلى الترتيب الزمني عند عدم توفر إشارات محلية', () {
    final result = RecommendationEngine.rank(
      sessions: [session('later', days: 4), session('sooner', days: 1)],
      userId: 'me',
      ratingsByUser: const {},
      eligibleRatedSessionIdsByUser: const {},
      savedSessionIds: const {},
      topicsBySession: const {},
      now: now,
    );
    expect(result.map((item) => item.id), ['sooner', 'later']);
  });
}
