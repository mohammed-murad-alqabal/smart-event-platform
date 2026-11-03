import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:smart_event_platform/app/app_providers.dart';
import 'package:smart_event_platform/app/app_theme.dart';
import 'package:smart_event_platform/features/design/presentation/pages/live_design_pages.dart';
import 'package:smart_event_platform/features/events/domain/entities/event.dart';

import '../helpers/load_app_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(loadAppFonts);

  tearDown(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  testWidgets(
    'screen 23 Search renders the production page with local fixtures',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            eventsProvider.overrideWith((ref) async => _searchFixtures),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: SearchPage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SearchPage), findsOneWidget);
      expect(find.text('البحث'), findsOneWidget);
      expect(find.text('ابحث عن فعالية محلية'), findsOneWidget);
      expect(find.text('تطبيقات الذكاء الاصطناعي'), findsOneWidget);
      expect(find.text('أمن البيانات'), findsOneWidget);
      expect(find.text('مؤتمر التقنية السنوي'), findsOneWidget);
      expect(find.text('مستقبل التحول الرقمي'), findsOneWidget);

      await expectLater(
        find.byType(SearchPage),
        matchesGoldenFile('../goldens/visual_screen_23.png'),
      );
    },
  );
}

final _fixtureDate = DateTime.utc(2026, 5, 25);

final List<Event> _searchFixtures = [
  Event(
    id: 'fixture-search-ai',
    organizerId: 'fixture-organizer',
    title: 'تطبيقات الذكاء الاصطناعي',
    description: 'جلسة حول تطبيقات الذكاء الاصطناعي في الأعمال',
    startsAt: DateTime.utc(2026, 5, 25, 10, 30),
    endsAt: DateTime.utc(2026, 5, 25, 12),
    location: 'جدة',
    capacity: 120,
    status: 'active',
    createdAt: _fixtureDate,
  ),
  Event(
    id: 'fixture-search-security',
    organizerId: 'fixture-organizer',
    title: 'أمن البيانات',
    description: 'أفضل ممارسات أمن البيانات والخصوصية',
    startsAt: DateTime.utc(2026, 5, 25, 13),
    endsAt: DateTime.utc(2026, 5, 25, 15),
    location: 'جدة',
    capacity: 180,
    status: 'active',
    createdAt: _fixtureDate,
  ),
  Event(
    id: 'fixture-search-conference',
    organizerId: 'fixture-organizer',
    title: 'مؤتمر التقنية السنوي',
    description: 'فعالية تقنية سنوية',
    startsAt: DateTime.utc(2026, 5, 28, 9),
    endsAt: DateTime.utc(2026, 5, 28, 17),
    location: 'الرياض',
    capacity: 500,
    status: 'active',
    createdAt: _fixtureDate,
  ),
  Event(
    id: 'fixture-search-digital',
    organizerId: 'fixture-organizer',
    title: 'مستقبل التحول الرقمي',
    description: 'حلول التحول الرقمي للمؤسسات',
    startsAt: DateTime.utc(2026, 5, 25, 15, 30),
    endsAt: DateTime.utc(2026, 5, 25, 17),
    location: 'جدة',
    capacity: 220,
    status: 'active',
    createdAt: _fixtureDate,
  ),
];
