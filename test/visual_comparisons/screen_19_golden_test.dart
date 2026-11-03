import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/features/design/presentation/pages/live_design_pages.dart';
import '../../lib/features/events/domain/entities/event.dart';
import '../../lib/features/reports/domain/entities/local_report.dart';
import '../helpers/load_app_fonts.dart';

/// Explicit local-only fixture for the production ratings page.
/// No Firebase, SQLite, network, device permissions, or fabricated feedback
/// model is used: this reflects the fields the current production page reads.
final _fixtureOrganizerEvent = Event(
  id: 'fixture-screen-19-event',
  organizerId: 'fixture-screen-19-organizer',
  title: 'مؤتمر الابتكار والتقنية 2026',
  description: 'فعالية ثابتة لاختبار العرض المرئي.',
  startsAt: DateTime.utc(2026, 5, 1, 9),
  endsAt: DateTime.utc(2026, 5, 1, 17),
  registrationClosesAt: DateTime.utc(2026, 4, 30, 23),
  location: 'قاعة الاختبار',
  capacity: 240,
  status: 'active',
  createdAt: DateTime.utc(2026, 1, 1),
);

final _fixtureReport = LocalEventReport(
  eventId: _fixtureOrganizerEvent.id,
  eventTitle: _fixtureOrganizerEvent.title,
  status: _fixtureOrganizerEvent.status,
  startsAt: _fixtureOrganizerEvent.startsAt,
  capacity: _fixtureOrganizerEvent.capacity,
  sessionCount: 3,
  registrationCount: 84,
  attendedParticipantCount: 67,
  attendanceCheckInCount: 67,
  averageRating: 4.6,
  ratingCount: 25,
  attendees: const <ReportAttendee>[],
);

Widget _fixturePage() => ProviderScope(
  overrides: [
    organizerEventsProvider.overrideWith(
      (ref) async => <Event>[_fixtureOrganizerEvent],
    ),
    localEventReportProvider(
      const ReportQuery(eventId: 'fixture-screen-19-event'),
    ).overrideWith((ref) async => _fixtureReport),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const Directionality(
      textDirection: TextDirection.rtl,
      child: RatingsFeedbackPage(),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets(
    'screen 19 golden renders the production ratings page with local fixture',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_fixturePage());
      await tester.pumpAndSettle();

      expect(find.byType(RatingsFeedbackPage), findsOneWidget);
      expect(find.text('التقييمات والملاحظات'), findsOneWidget);
      expect(find.text('4.6'), findsOneWidget);
      expect(find.textContaining('25 تقييم محلي'), findsOneWidget);

      await expectLater(
        find.byType(RatingsFeedbackPage),
        matchesGoldenFile('../goldens/visual_screen_19.png'),
      );
    },
  );
}
