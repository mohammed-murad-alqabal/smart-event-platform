import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/features/events/domain/entities/event.dart';
import '../../lib/features/organizer/domain/organizer_management_service.dart';
import '../../lib/features/organizer/domain/organizer_report_service.dart';
import '../../lib/features/organizer/presentation/pages/organizer_reports_page.dart';
import '../helpers/load_app_fonts.dart';

const _organizerId = 'organizer-screen-20-fixture';
const _eventId = 'event-screen-20-fixture';

final _fixtureEvent = Event(
  id: _eventId,
  organizerId: _organizerId,
  title: 'مؤتمر الابتكار المحلي',
  description: 'فعالية اختبارية ثابتة لمقارنة شاشة تصدير التقارير.',
  startsAt: DateTime.utc(2026, 6, 15, 9),
  endsAt: DateTime.utc(2026, 6, 15, 17),
  location: 'قاعة المدينة',
  capacity: 250,
  eventType: 'conference',
  roomCount: 2,
  qrEnabled: true,
  publicRegistrationEnabled: true,
  status: 'active',
  createdAt: DateTime.utc(2026, 1, 10),
);

final _fixtureReport = OrganizerEventReport(
  eventId: _eventId,
  eventTitle: _fixtureEvent.title,
  sessionCount: 2,
  registrationCount: 86,
  attendedParticipantCount: 64,
  attendanceCheckInCount: 78,
  ratingCount: 9,
  averageRating: 4.2,
  ratingDistribution: {1: 0, 2: 1, 3: 1, 4: 3, 5: 4},
  ticketStatusCounts: {
    'issued': 8,
    'used': 64,
    'expired': 2,
    'cancelled': 12,
    'missing': 0,
  },
  sessionMetrics: const [
    OrganizerSessionMetrics(
      sessionId: 'session-screen-20-a',
      sessionTitle: 'الجلسة الافتتاحية',
      speakerId: 'speaker-screen-20-a',
      speakerName: 'د. ليلى الحربي',
      uniqueAttendees: 42,
      checkInCount: 42,
      ratingCount: 5,
      averageRating: 4.4,
      ratingDistribution: {1: 0, 2: 0, 3: 1, 4: 1, 5: 3},
    ),
    OrganizerSessionMetrics(
      sessionId: 'session-screen-20-b',
      sessionTitle: 'ورشة الابتكار التطبيقي',
      speakerId: 'speaker-screen-20-b',
      speakerName: 'م. عمر السالم',
      uniqueAttendees: 36,
      checkInCount: 36,
      ratingCount: 4,
      averageRating: 4.0,
      ratingDistribution: {1: 0, 2: 1, 3: 0, 4: 2, 5: 1},
    ),
  ],
  speakerMetrics: const [
    OrganizerSpeakerMetrics(
      speakerId: 'speaker-screen-20-a',
      speakerName: 'د. ليلى الحربي',
      sessionCount: 1,
      ratingCount: 5,
      averageRating: 4.4,
      ratingDistribution: {1: 0, 2: 0, 3: 1, 4: 1, 5: 3},
    ),
    OrganizerSpeakerMetrics(
      speakerId: 'speaker-screen-20-b',
      speakerName: 'م. عمر السالم',
      sessionCount: 1,
      ratingCount: 4,
      averageRating: 4.0,
      ratingDistribution: {1: 0, 2: 1, 3: 0, 4: 2, 5: 1},
    ),
  ],
  attendees: [
    OrganizerAttendee(
      userId: 'participant-screen-20-fixture',
      name: 'مشارك تجريبي',
      email: 'participant.screen20@example.test',
      eventId: _eventId,
      eventTitle: _fixtureEvent.title,
      registeredAt: DateTime.utc(2026, 5, 20, 10),
      ticketStatus: 'issued',
      attendedSessions: 2,
    ),
  ],
);

final _fixtureAttendance = [
  OrganizerAttendanceRecord(
    userName: 'مشارك تجريبي',
    email: 'participant.screen20@example.test',
    eventId: _eventId,
    eventTitle: _fixtureEvent.title,
    sessionId: 'session-screen-20-fixture',
    sessionTitle: 'الجلسة الافتتاحية',
    checkedInAt: DateTime.utc(2026, 6, 15, 9, 30),
    ticketId: 'ticket-screen-20-fixture',
  ),
];

Widget _fixturePage() => ProviderScope(
  overrides: [
    organizerEventsProvider.overrideWith((ref) async => [_fixtureEvent]),
    organizerEventReportProvider(const OrganizerReportFilter(eventId: _eventId))
        .overrideWith((ref) async => _fixtureReport),
    organizerAttendanceLogProvider.overrideWith(
      (ref, eventId) async => _fixtureAttendance,
    ),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const OrganizerReportsPage(initialEventId: _eventId),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets(
    'screen 20 Export reports renders production page with explicit local fixture',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_fixturePage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(OrganizerReportsPage), findsOneWidget);
      expect(find.text('التقارير'), findsWidgets);

      await expectLater(
        find.byType(OrganizerReportsPage),
        matchesGoldenFile('../goldens/visual_screen_20.png'),
      );
    },
  );

  testWidgets('screen 20 shows session analytics details', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_fixturePage());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    final reportScroll = find.byKey(const Key('organizer-reports-scroll'));
    await tester.drag(reportScroll, const Offset(0, -550));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.drag(reportScroll, const Offset(0, -450));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.drag(reportScroll, const Offset(0, -130));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('الحضور والتقييم حسب الجلسة'), findsOneWidget);
    expect(find.text('الجلسة الافتتاحية'), findsOneWidget);
    expect(find.text('د. ليلى الحربي'), findsWidgets);
    await expectLater(
      find.byType(OrganizerReportsPage),
      matchesGoldenFile('../goldens/visual_screen_20_details.png'),
    );
    await tester.drag(reportScroll, const Offset(0, -550));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('حالات التذاكر المحلية'), findsOneWidget);
    expect(find.textContaining('منتهية: 2'), findsOneWidget);
    await expectLater(
      find.byType(OrganizerReportsPage),
      matchesGoldenFile('../goldens/visual_screen_20_tickets.png'),
    );
  });

  testWidgets('فلتر تقرير المنظم يتضمن حالة التذكرة المنتهية', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_fixturePage());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text('كل الحالات'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('منتهية'), findsOneWidget);
  });
}
