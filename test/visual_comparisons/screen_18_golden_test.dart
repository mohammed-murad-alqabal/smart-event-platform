import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/features/design/presentation/pages/live_design_pages.dart';
import '../../lib/features/events/domain/entities/event.dart';
import '../../lib/features/organizer/domain/organizer_management_service.dart';
import '../helpers/load_app_fonts.dart';

final _fixtureEvent = Event(
  id: 'fixture-attendance-event-18',
  organizerId: 'fixture-organizer-18',
  title: 'مؤتمر الابتكار المحلي',
  description: 'بيانات فعالية ثابتة لاختبار المقارنة المرئية.',
  startsAt: DateTime.utc(2026, 5, 25, 9),
  endsAt: DateTime.utc(2026, 5, 25, 17),
  registrationClosesAt: DateTime.utc(2026, 5, 24, 23),
  location: 'قاعة الابتكار',
  capacity: 342,
  status: 'active',
  createdAt: DateTime.utc(2026, 1, 1),
);

final _fixtureAttendance = [
  OrganizerAttendanceRecord(
    userName: 'سارة أحمد',
    email: 'sara@example.test',
    eventId: _fixtureEvent.id,
    eventTitle: _fixtureEvent.title,
    sessionId: 'fixture-session-1',
    sessionTitle: 'الجلسة الافتتاحية',
    checkedInAt: DateTime.utc(2026, 5, 25, 8, 42),
    ticketId: 'fixture-ticket-1',
  ),
  OrganizerAttendanceRecord(
    userName: 'محمد علي',
    email: 'mohamed@example.test',
    eventId: _fixtureEvent.id,
    eventTitle: _fixtureEvent.title,
    sessionId: 'fixture-session-1',
    sessionTitle: 'الجلسة الافتتاحية',
    checkedInAt: DateTime.utc(2026, 5, 25, 8, 47),
    ticketId: 'fixture-ticket-2',
  ),
  OrganizerAttendanceRecord(
    userName: 'ليان حسن',
    email: 'layan@example.test',
    eventId: _fixtureEvent.id,
    eventTitle: _fixtureEvent.title,
    sessionId: 'fixture-session-2',
    sessionTitle: 'ورشة العمل الأولى',
    checkedInAt: DateTime.utc(2026, 5, 25, 9, 3),
    ticketId: 'fixture-ticket-3',
  ),
];

Widget _fixturePage() => ProviderScope(
  overrides: [
    organizerEventsProvider.overrideWith((ref) async => [_fixtureEvent]),
    organizerAttendanceLogProvider.overrideWith(
      (ref, eventId) async => eventId == _fixtureEvent.id
          ? _fixtureAttendance
          : const <OrganizerAttendanceRecord>[],
    ),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const Directionality(
      textDirection: TextDirection.rtl,
      child: AttendanceLogPage(),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets(
    'screen 18 golden uses production attendance page with local fixtures',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_fixturePage());
      await tester.pumpAndSettle();

      expect(find.byType(AttendanceLogPage), findsOneWidget);
      expect(find.text('مؤتمر الابتكار المحلي'), findsOneWidget);
      expect(find.text('سارة أحمد'), findsOneWidget);
      expect(find.text('محمد علي'), findsOneWidget);
      expect(find.text('ليان حسن'), findsOneWidget);
      await expectLater(
        find.byType(AttendanceLogPage),
        matchesGoldenFile('../goldens/visual_screen_18.png'),
      );
    },
  );
}
