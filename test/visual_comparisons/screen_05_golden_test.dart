import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:smart_event_platform/app/app_providers.dart';
import 'package:smart_event_platform/app/app_theme.dart';
import 'package:smart_event_platform/features/auth/domain/entities/user.dart';
import 'package:smart_event_platform/features/events/domain/entities/event.dart';
import 'package:smart_event_platform/features/events/presentation/pages/home_page.dart';
import 'package:smart_event_platform/core/sync/sync_manager.dart';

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
    'screen 05 Home renders the production page with local fixtures',
    (tester) async {
      final view = tester.view;
      view.physicalSize = const Size(390, 844);
      view.devicePixelRatio = 1.0;

      final now = DateTime.utc(2026, 11, 4, 12);
      final fixtures = _homeFixtures(now);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appNowProvider.overrideWith((ref) => now),
            eventsProvider.overrideWith((ref) async => fixtures),
            currentUserProvider.overrideWith(
              (ref) async => User(
                id: 'fixture-participant-05',
                name: 'صالح',
                email: 'fixture-05@local.test',
                role: 'participant',
                createdAt: now.subtract(const Duration(days: 30)),
              ),
            ),
            syncSnapshotProvider.overrideWith(
              (ref) async => const SyncSnapshot(
                availability: SyncAvailability.localOnly,
                pendingCount: 0,
              ),
            ),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: HomePage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('مرحباً، صالح'), findsOneWidget);
      expect(find.text('فعاليات قادمة'), findsOneWidget);
      expect(find.text('فعالية نشطة الآن'), findsOneWidget);
      expect(find.text('التسجيل'), findsWidgets);
      expect(find.text('مؤتمر الذكاء الاصطناعي'), findsOneWidget);

      await expectLater(
        find.byType(HomePage),
        matchesGoldenFile('../goldens/visual_screen_05.png'),
      );
    },
  );
}

List<Event> _homeFixtures(DateTime now) => [
  Event(
    id: 'fixture-ai-05',
    organizerId: 'fixture-organizer',
    title: 'مؤتمر الذكاء الاصطناعي',
    description: 'حلول الذكاء الاصطناعي والبيانات',
    startsAt: DateTime(now.year, now.month, now.day + 7, 10).toUtc(),
    endsAt: DateTime(now.year, now.month, now.day + 7, 16).toUtc(),
    location: 'جامعة صنعاء - صنعاء',
    capacity: 300,
    status: 'active',
    createdAt: now.subtract(const Duration(days: 10)),
  ),
  Event(
    id: 'fixture-marketing-05',
    organizerId: 'fixture-organizer',
    title: 'ملتقى التسويق الرقمي',
    description: 'استراتيجيات التسويق الرقمي',
    startsAt: DateTime(now.year, now.month, now.day + 14, 9).toUtc(),
    endsAt: DateTime(now.year, now.month, now.day + 14, 15).toUtc(),
    location: 'جامعة صنعاء - صنعاء',
    capacity: 180,
    status: 'active',
    createdAt: now.subtract(const Duration(days: 8)),
  ),
  Event(
    id: 'fixture-security-05',
    organizerId: 'fixture-organizer',
    title: 'ندوة الأمن السيبراني',
    description: 'حماية الأنظمة والخصوصية',
    startsAt: DateTime(now.year, now.month, now.day + 21, 11).toUtc(),
    endsAt: DateTime(now.year, now.month, now.day + 21, 14).toUtc(),
    location: 'جامعة صنعاء - صنعاء',
    capacity: 120,
    status: 'active',
    createdAt: now.subtract(const Duration(days: 6)),
  ),
  Event(
    id: 'fixture-live-05',
    organizerId: 'fixture-organizer',
    title: 'مؤتمر ريادة الأعمال - قاعة الحفلات',
    description: 'جلسة مباشرة مع رواد الأعمال',
    startsAt: now.subtract(const Duration(minutes: 20)),
    endsAt: now.add(const Duration(hours: 3)),
    location: 'جامعة صنعاء - صنعاء',
    capacity: 250,
    status: 'active',
    createdAt: now.subtract(const Duration(days: 2)),
  ),
];
