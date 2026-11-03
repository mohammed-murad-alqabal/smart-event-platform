import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/features/program/domain/entities/session.dart';
import '../../lib/features/recommendations/presentation/pages/recommendations_page.dart';
import '../helpers/load_app_fonts.dart';

/// Explicit local fixture: no Firebase, SQLite, network, permissions, or device
/// APIs are used while rendering the production recommendations page.
final _fixtureSessions = <Session>[
  Session(
    id: 'fixture-session-09-1',
    eventId: 'fixture-event-09',
    title: 'الذكاء الاصطناعي في تصميم تجارب الفعاليات',
    description: 'كيف نصنع تجارب أكثر ذكاءً وتأثيراً للحضور؟',
    startsAt: DateTime(2026, 5, 1, 9, 30),
    endsAt: DateTime(2026, 5, 1, 10, 30),
  ),
  Session(
    id: 'fixture-session-09-2',
    eventId: 'fixture-event-09',
    title: 'بناء مجتمعات مهنية مستدامة',
    description: 'أفكار عملية لتحويل اللقاءات إلى علاقات مستمرة.',
    startsAt: DateTime(2026, 5, 1, 11),
    endsAt: DateTime(2026, 5, 1, 12),
  ),
  Session(
    id: 'fixture-session-09-3',
    eventId: 'fixture-event-09',
    title: 'الابتكار من الفكرة إلى الأثر',
    description: 'نماذج وأدوات لتطوير مبادرات قابلة للقياس.',
    startsAt: DateTime(2026, 5, 1, 13, 30),
    endsAt: DateTime(2026, 5, 1, 14, 30),
  ),
  Session(
    id: 'fixture-session-09-4',
    eventId: 'fixture-event-09',
    title: 'مستقبل العمل والتعلم في المنطقة',
    description: 'قراءة في المهارات الجديدة وفرص التعاون.',
    startsAt: DateTime(2026, 5, 1, 15),
    endsAt: DateTime(2026, 5, 1, 16),
  ),
];

class _FixtureSavedSessionController extends SavedSessionController {
  @override
  Future<bool> build(String sessionId) async => false;
}

Widget _fixturePage() => ProviderScope(
  overrides: [
    recommendationsProvider.overrideWith(
      (ref) async => List<Session>.unmodifiable(_fixtureSessions),
    ),
    savedSessionControllerProvider.overrideWith(
      _FixtureSavedSessionController.new,
    ),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const Scaffold(body: RecommendationsPage()),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets(
    'screen 09 golden renders the production page with local fixture',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_fixturePage());
      await tester.pumpAndSettle();

      expect(find.byType(RecommendationsPage), findsOneWidget);
      expect(find.text('جلسات مقترحة لك'), findsOneWidget);
      expect(
        DefaultTextStyle.of(tester.element(find.text('جلسات مقترحة لك')))
            .style
            .fontFamily,
        'NotoSansArabic',
      );
      expect(find.text('كاميرا فعلية'), findsNothing);
      await expectLater(
        find.byType(RecommendationsPage),
        matchesGoldenFile('../goldens/visual_screen_09.png'),
      );
    },
  );
}
