import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/features/events/domain/entities/event.dart';
import '../../lib/features/events/presentation/pages/event_details_page.dart';
import '../../lib/features/program/domain/entities/session.dart';
import '../../lib/features/tickets/data/models/ticket_model.dart';
import '../helpers/load_app_fonts.dart';

final _fixtureEvent = Event(
  id: 'fixture-event-details-06',
  organizerId: 'fixture-organizer-06',
  title: 'مؤتمر الذكاء الاصطناعي',
  description: 'مؤتمر علمي متخصص يجمع خبراء الذكاء الاصطناعي لمناقشة أحدث التطورات والابتكارات في هذا المجال وتطبيقاتها المستقبلية في مختلف القطاعات.',
  startsAt: DateTime.utc(2026, 5, 25, 6),
  endsAt: DateTime.utc(2026, 5, 25, 14),
  location: 'صنعاء - جامعة صنعاء',
  capacity: 300,
  status: 'active',
  createdAt: DateTime.utc(2026, 1, 1),
);

final _fixtureSessions = <Session>[
  Session(
    id: 'fixture-session-06-1',
    eventId: 'fixture-event-details-06',
    title: 'الجلسة الافتتاحية',
    description: 'الجلسة الافتتاحية للمؤتمر.',
    startsAt: DateTime.utc(2026, 5, 25, 6),
    endsAt: DateTime.utc(2026, 5, 25, 7),
  ),
  Session(
    id: 'fixture-session-06-2',
    eventId: 'fixture-event-details-06',
    title: 'تطبيقات الذكاء الاصطناعي',
    description: 'جلسة تطبيقية.',
    startsAt: DateTime.utc(2026, 5, 25, 8),
    endsAt: DateTime.utc(2026, 5, 25, 10),
  ),
];

class _FixtureRegistrationController extends RegistrationController {
  @override
  Future<TicketModel?> build(String eventId) async => null;
}

Widget _fixturePage({Event? event}) {
  final shownEvent = event ?? _fixtureEvent;
  return ProviderScope(
    overrides: [
      eventProvider(shownEvent.id).overrideWith((ref) async => shownEvent),
      sessionsProvider(shownEvent.id)
          .overrideWith((ref) async => _fixtureSessions),
      eventRegistrationCountProvider(shownEvent.id)
          .overrideWith((ref) async => 45),
      registrationControllerProvider.overrideWith(
        _FixtureRegistrationController.new,
      ),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: EventDetailsPage(eventId: shownEvent.id),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets('screen 06 event details production page golden', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_fixturePage());
    await tester.pumpAndSettle();

    expect(find.byType(EventDetailsPage), findsOneWidget);
    expect(find.text('مؤتمر الذكاء الاصطناعي'), findsOneWidget);
    await expectLater(
      find.byType(EventDetailsPage),
      matchesGoldenFile('../goldens/visual_screen_06.png'),
    );
  });

  testWidgets(
    'Spark mode labels cached catalog data and disables seat booking',
    (tester) async {
      final startsAt = DateTime.now().toUtc().add(const Duration(days: 3));
      final publicEvent = Event(
        id: _fixtureEvent.id,
        organizerId: Event.publicCatalogOrganizerId,
        title: _fixtureEvent.title,
        description: _fixtureEvent.description,
        startsAt: startsAt,
        endsAt: startsAt.add(const Duration(hours: 8)),
        location: _fixtureEvent.location,
        capacity: _fixtureEvent.capacity,
        publicRegistrationEnabled: true,
        isPublished: true,
        status: 'active',
        createdAt: _fixtureEvent.createdAt,
      );

      await tester.pumpWidget(_fixturePage(event: publicEvent));
      await tester.pumpAndSettle();

      expect(find.textContaining('الكتالوج السحابي غير مفعّل'), findsOneWidget);
      final bookingButton = find.widgetWithText(
        ElevatedButton,
        'الحجز السحابي غير متاح في هذه النسخة',
      );
      expect(bookingButton, findsOneWidget);
      expect(tester.widget<ElevatedButton>(bookingButton).onPressed, isNull);
    },
  );
}
