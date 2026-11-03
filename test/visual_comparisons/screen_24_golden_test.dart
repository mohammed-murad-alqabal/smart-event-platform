import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/features/design/presentation/pages/live_design_pages.dart';
import '../../lib/features/events/domain/entities/event.dart';
import '../../lib/features/tickets/data/models/ticket_model.dart';
import '../helpers/load_app_fonts.dart';

final _fixtureTickets = <TicketModel>[
  _ticket('screen-24-ticket-1', 'screen-24-event-1'),
  _ticket('screen-24-ticket-2', 'screen-24-event-2'),
  _ticket('screen-24-ticket-3', 'screen-24-event-3'),
  _ticket('screen-24-ticket-4', 'screen-24-event-4'),
  _ticket('screen-24-ticket-5', 'screen-24-event-5'),
  _ticket('screen-24-ticket-6', 'screen-24-event-6'),
];

final _fixtureEvents = <String, Event>{
  for (var index = 0; index < 6; index++)
    'screen-24-event-${index + 1}': _event(index + 1),
};

TicketModel _ticket(String id, String eventId) => TicketModel(
  id: id,
  registrationId: 'screen-24-registration-$eventId',
  qrNonce: 'screen-24-qr-$eventId',
  issuedAt: DateTime.utc(2026, 11, 3, 8),
  status: 'issued',
);

Event _event(int number) => Event(
  id: 'screen-24-event-$number',
  organizerId: 'screen-24-organizer',
  title: 'فعالية fixture رقم $number',
  description: 'بيانات فعالية محلية صريحة لاختبار الشاشة 24',
  startsAt: DateTime.utc(2027, 1, number, 10),
  endsAt: DateTime.utc(2027, 1, number, 12),
  location: 'قاعة الاختبار',
  capacity: 100,
  status: 'published',
  createdAt: DateTime.utc(2026, 11, 3),
);

Widget _screen24Fixture() => ProviderScope(
  overrides: [
    currentTicketsProvider.overrideWith((ref) async => _fixtureTickets),
    ticketEventProvider.overrideWith((ref, ticket) async {
      final eventId = ticket.id.replaceFirst(
        'screen-24-ticket-',
        'screen-24-event-',
      );
      return _fixtureEvents[eventId];
    }),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const Directionality(
      textDirection: TextDirection.rtl,
      child: NotificationsPage(),
    ),
  ),
);

void _useReferenceViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets('screen 24 notifications renders the production page', (
    tester,
  ) async {
    _useReferenceViewport(tester);
    await tester.pumpWidget(_screen24Fixture());
    await tester.pumpAndSettle();

    expect(find.byType(NotificationsPage), findsOneWidget);
    expect(find.text('الإشعارات'), findsOneWidget);
    expect(find.text('تذكير: فعالية fixture رقم 1'), findsOneWidget);
    expect(find.text('تذكير: فعالية fixture رقم 6'), findsOneWidget);

    await expectLater(
      find.byType(NotificationsPage),
      matchesGoldenFile('../goldens/visual_screen_24.png'),
    );
  });
}
