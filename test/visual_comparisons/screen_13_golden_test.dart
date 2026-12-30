import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../../lib/features/events/domain/entities/event.dart';
import '../../lib/features/organizer/domain/organizer_report_service.dart';
import '../../lib/features/organizer/presentation/pages/organizer_dashboard_page.dart';
import '../helpers/load_app_fonts.dart';

final _fixtureOrganizerEvents = <Event>[
  Event(
    id: 'fixture-event-1',
    organizerId: 'fixture-organizer',
    title: 'ملتقى التقنية والابتكار',
    description: 'بيانات fixture محلية ثابتة لاختبار لوحة المنظم.',
    startsAt: DateTime.utc(2026, 12, 10, 9),
    endsAt: DateTime.utc(2026, 12, 10, 17),
    registrationClosesAt: DateTime.utc(2026, 12, 9, 23),
    location: 'قاعة الابتكار',
    capacity: 120,
    status: 'active',
    createdAt: DateTime.utc(2026, 1, 1),
  ),
  Event(
    id: 'fixture-event-2',
    organizerId: 'fixture-organizer',
    title: 'ورشة التصميم الرقمي',
    description: 'بيانات fixture محلية ثابتة لاختبار الرسم البياني.',
    startsAt: DateTime.utc(2026, 12, 12, 10),
    endsAt: DateTime.utc(2026, 12, 12, 15),
    registrationClosesAt: DateTime.utc(2026, 12, 11, 23),
    location: 'قاعة الإبداع',
    capacity: 95,
    status: 'active',
    createdAt: DateTime.utc(2026, 1, 1),
  ),
  Event(
    id: 'fixture-event-3',
    organizerId: 'fixture-organizer',
    title: 'جلسة القيادة المستدامة',
    description: 'بيانات fixture محلية ثابتة لاختبار بطاقة الفعالية.',
    startsAt: DateTime.utc(2026, 12, 14, 11),
    endsAt: DateTime.utc(2026, 12, 14, 14),
    registrationClosesAt: DateTime.utc(2026, 12, 13, 23),
    location: 'المسرح الرئيسي',
    capacity: 60,
    status: 'active',
    createdAt: DateTime.utc(2026, 1, 1),
  ),
];

final _fixtureSummary = OrganizerOperationalSummary(
  totalEvents: 3,
  upcomingEvents: _fixtureOrganizerEvents,
  totalRegistrations: 214,
  totalCheckIns: 168,
  totalUniqueParticipants: 143,
  ratingCount: 52,
  averageRating: 4.3,
  ratingDistribution: {1: 1, 2: 2, 3: 8, 4: 16, 5: 25},
  ticketStatusCounts: {
    'issued': 46,
    'used': 168,
    'expired': 3,
    'cancelled': 7,
    'missing': 0,
  },
  lowCapacityEvents: [_fixtureOrganizerEvents.first],
);

class _FixtureNotificationsController
    extends NotificationPreferencesController {
  @override
  Future<bool> build() async => false;
}

Widget _fixturePage({String role = 'organizer'}) => ProviderScope(
  overrides: [
    currentUserProvider.overrideWith(
      (ref) async => User(
        id: 'fixture-user',
        name: 'مستخدم الاختبار',
        email: 'fixture@example.com',
        role: role,
        createdAt: DateTime.utc(2026, 1, 1),
      ),
    ),
    organizerOperationalSummaryProvider.overrideWith(
      (ref) async => _fixtureSummary,
    ),
    notificationsEnabledProvider.overrideWith(
      () => _FixtureNotificationsController(),
    ),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    home: const OrganizerDashboardPage(),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets(
    'screen 13 organizer dashboard golden uses production page and fixture',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_fixturePage());
      await tester.pumpAndSettle();

      expect(find.byType(OrganizerDashboardPage), findsOneWidget);
      expect(find.text('168'), findsOneWidget);
      expect(find.text('214'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('143'), findsOneWidget);
      expect(find.text('52'), findsOneWidget);
      expect(find.text('4.3'), findsOneWidget);
      expect(find.text('الحضور الفريد'), findsOneWidget);
      expect(find.text('دخول الجلسات'), findsOneWidget);
      expect(find.textContaining('منتهية 3'), findsOneWidget);

      await expectLater(
        find.byType(OrganizerDashboardPage),
        matchesGoldenFile('../goldens/visual_screen_13.png'),
      );
    },
  );

  testWidgets('shows the signed-in admin role on organizer operations', (
    tester,
  ) async {
    await tester.pumpWidget(_fixturePage(role: 'admin'));
    await tester.pumpAndSettle();

    expect(find.text('مدير'), findsOneWidget);
    expect(find.text('منظم'), findsNothing);
  });
}
