import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/features/events/domain/entities/event.dart';
import '../../lib/features/organizer/domain/organizer_management_service.dart';
import '../../lib/features/organizer/presentation/pages/organizer_attendees_page.dart';
import '../helpers/load_app_fonts.dart';

final _event = Event(
  id: 'fixture-event-16',
  organizerId: 'fixture-organizer-16',
  title: 'مؤتمر التقنية والابتكار',
  description: 'بيانات محلية صريحة لاختبار العرض المرئي.',
  startsAt: DateTime.utc(2026, 11, 20, 9),
  endsAt: DateTime.utc(2026, 11, 20, 17),
  registrationClosesAt: DateTime.utc(2026, 11, 19, 23),
  location: 'قاعة المؤتمرات الرئيسية',
  capacity: 300,
  status: 'active',
  createdAt: DateTime.utc(2026, 10, 1),
);

final _attendees = <OrganizerAttendee>[
  OrganizerAttendee(
    userId: 'fixture-user-16-1',
    name: 'ليان أحمد',
    email: 'layan@example.test',
    eventId: 'fixture-event-16',
    eventTitle: 'مؤتمر التقنية والابتكار',
    registeredAt: DateTime.utc(2026, 11, 1, 10),
    ticketStatus: 'issued',
    attendedSessions: 2,
  ),
  OrganizerAttendee(
    userId: 'fixture-user-16-2',
    name: 'عمر خالد',
    email: 'omar@example.test',
    eventId: 'fixture-event-16',
    eventTitle: 'مؤتمر التقنية والابتكار',
    registeredAt: DateTime.utc(2026, 11, 2, 12),
    ticketStatus: 'issued',
    attendedSessions: 0,
  ),
  OrganizerAttendee(
    userId: 'fixture-user-16-3',
    name: 'سارة محمود',
    email: 'sara@example.test',
    eventId: 'fixture-event-16',
    eventTitle: 'مؤتمر التقنية والابتكار',
    registeredAt: DateTime.utc(2026, 11, 3, 9),
    ticketStatus: 'pending',
    attendedSessions: 1,
  ),
];

Widget _fixturePage() => ProviderScope(
  overrides: [
    organizerEventsProvider.overrideWith((ref) async => [_event]),
    organizerAttendeesProvider.overrideWith((ref, eventId) async => _attendees),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    home: const OrganizerAttendeesPage(initialEventId: _eventId),
  ),
);

const _eventId = 'fixture-event-16';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets('screen 16 attendees management golden uses production page', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_fixturePage());
    await tester.pumpAndSettle();

    expect(find.byType(OrganizerAttendeesPage), findsOneWidget);
    expect(find.text('ليان أحمد'), findsOneWidget);
    expect(find.text('عمر خالد'), findsOneWidget);
    expect(find.text('PDF بطاقات التذاكر'), findsOneWidget);

    await expectLater(
      find.byType(OrganizerAttendeesPage),
      matchesGoldenFile('../goldens/visual_screen_16.png'),
    );
  });
}
