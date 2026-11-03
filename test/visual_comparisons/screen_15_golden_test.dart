import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/features/events/domain/entities/event.dart';
import '../../lib/features/organizer/presentation/pages/organizer_sessions_page.dart';
import '../../lib/features/program/domain/entities/room.dart';
import '../../lib/features/program/domain/entities/session.dart';
import '../../lib/features/program/domain/entities/speaker.dart';
import '../helpers/load_app_fonts.dart';

const _eventId = 'fixture-event-screen-15';

final _fixtureEvent = Event(
  id: _eventId,
  organizerId: 'fixture-organizer-screen-15',
  title: 'مؤتمر الذكاء الاصطناعي',
  description: 'بيانات fixture محلية صريحة لاختبار الشاشة 15.',
  startsAt: DateTime.utc(2026, 5, 20, 8),
  endsAt: DateTime.utc(2026, 5, 20, 18),
  location: 'مركز المؤتمرات',
  capacity: 500,
  status: 'active',
  createdAt: DateTime.utc(2026, 1, 1),
);

final _fixtureRooms = <Room>[
  const Room(
    id: 'fixture-room-201',
    eventId: _eventId,
    name: 'قاعة 201',
    capacity: 150,
  ),
];

final _fixtureSpeakers = <Speaker>[
  const Speaker(
    id: 'fixture-speaker-1',
    eventId: _eventId,
    name: 'متحدث fixture',
    bio: 'متحدث محلي للاختبار البصري.',
  ),
];

final _fixtureSessions = <Session>[
  Session(
    id: 'fixture-session-01',
    eventId: _eventId,
    roomId: 'fixture-room-201',
    speakerId: 'fixture-speaker-1',
    title: 'تطبيقات الذكاء الاصطناعي في التعليم',
    description: 'جلسة fixture أولى.',
    startsAt: DateTime.utc(2026, 5, 20, 10),
    endsAt: DateTime.utc(2026, 5, 20, 11),
    maxAttendees: 150,
  ),
  Session(
    id: 'fixture-session-02',
    eventId: _eventId,
    roomId: 'fixture-room-201',
    speakerId: 'fixture-speaker-1',
    title: 'تطبيقات الذكاء الاصطناعي في التعليم',
    description: 'جلسة fixture ثانية.',
    startsAt: DateTime.utc(2026, 5, 20, 10),
    endsAt: DateTime.utc(2026, 5, 20, 11),
    maxAttendees: 150,
  ),
  Session(
    id: 'fixture-session-03',
    eventId: _eventId,
    roomId: 'fixture-room-201',
    speakerId: 'fixture-speaker-1',
    title: 'تطبيقات الذكاء الاصطناعي في التعليم',
    description: 'جلسة fixture ثالثة.',
    startsAt: DateTime.utc(2026, 5, 20, 10),
    endsAt: DateTime.utc(2026, 5, 20, 11),
    maxAttendees: 150,
  ),
  Session(
    id: 'fixture-session-04',
    eventId: _eventId,
    roomId: 'fixture-room-201',
    speakerId: 'fixture-speaker-1',
    title: 'تطبيقات الذكاء الاصطناعي في التعليم',
    description: 'جلسة fixture رابعة.',
    startsAt: DateTime.utc(2026, 5, 20, 10),
    endsAt: DateTime.utc(2026, 5, 20, 11),
    maxAttendees: 150,
  ),
];

Widget _screen15Fixture() => ProviderScope(
  overrides: [
    eventProvider(_eventId).overrideWith((ref) async => _fixtureEvent),
    organizerSessionsProvider(_eventId)
        .overrideWith((ref) async => _fixtureSessions),
    organizerRoomsProvider(_eventId).overrideWith((ref) async => _fixtureRooms),
    organizerSpeakersProvider(_eventId)
        .overrideWith((ref) async => _fixtureSpeakers),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    theme: AppTheme.light(),
    home: const OrganizerSessionsPage(eventId: _eventId),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets(
    'screen 15 Manage sessions golden uses production page and fixtures',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_screen15Fixture());
      await tester.pumpAndSettle();

      expect(find.byType(OrganizerSessionsPage), findsOneWidget);
      expect(find.text('مؤتمر الذكاء الاصطناعي'), findsOneWidget);
      expect(find.text('تطبيقات الذكاء الاصطناعي في التعليم'), findsWidgets);
      expect(find.text('قاعة 201'), findsWidgets);

      await expectLater(
        find.byType(OrganizerSessionsPage),
        matchesGoldenFile('../../test/goldens/visual_screen_15.png'),
      );
    },
  );
}
