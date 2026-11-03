import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/features/program/domain/entities/room.dart';
import '../../lib/features/program/domain/entities/session.dart';
import '../../lib/features/program/domain/entities/speaker.dart';
import '../../lib/features/program/presentation/pages/sessions_page.dart';
import '../helpers/load_app_fonts.dart';

final _fixtureSessions = <Session>[
  Session(
    id: 'fixture-session-01',
    eventId: 'fixture-event-07',
    roomId: 'fixture-room-01',
    speakerId: 'fixture-speaker-01',
    title: 'الابتكار في تجربة حضور الفعاليات',
    description: 'جلسة تعريفية حول تصميم التجارب الرقمية.',
    startsAt: DateTime.utc(2026, 5, 1, 10),
    endsAt: DateTime.utc(2026, 5, 1, 11),
  ),
  Session(
    id: 'fixture-session-02',
    eventId: 'fixture-event-07',
    roomId: 'fixture-room-01',
    speakerId: 'fixture-speaker-02',
    title: 'بناء مجتمعات تعلّم مستدامة',
    description: 'حلول عملية للتعاون وتبادل المعرفة.',
    startsAt: DateTime.utc(2026, 5, 1, 11, 30),
    endsAt: DateTime.utc(2026, 5, 1, 12, 30),
  ),
  Session(
    id: 'fixture-session-03',
    eventId: 'fixture-event-07',
    roomId: 'fixture-room-02',
    speakerId: 'fixture-speaker-01',
    title: 'ورشة أدوات التنظيم الذكي',
    description: 'تطبيقات عملية لإدارة برنامج الفعالية.',
    startsAt: DateTime.utc(2026, 5, 1, 14),
    endsAt: DateTime.utc(2026, 5, 1, 15, 30),
  ),
];

final _fixtureRooms = <String, Room>{
  'fixture-room-01': const Room(
    id: 'fixture-room-01',
    eventId: 'fixture-event-07',
    name: 'القاعة الرئيسية',
    capacity: 200,
  ),
  'fixture-room-02': const Room(
    id: 'fixture-room-02',
    eventId: 'fixture-event-07',
    name: 'قاعة الابتكار',
    capacity: 80,
  ),
};

final _fixtureSpeakers = <String, Speaker>{
  'fixture-speaker-01': const Speaker(
    id: 'fixture-speaker-01',
    eventId: 'fixture-event-07',
    name: 'د. ليان أحمد',
    bio: 'متحدثة تجريبية',
  ),
  'fixture-speaker-02': const Speaker(
    id: 'fixture-speaker-02',
    eventId: 'fixture-event-07',
    name: 'أ. سامر خالد',
    bio: 'متحدث تجريبي',
  ),
};

class _FixtureSavedSessionController extends SavedSessionController {
  @override
  Future<bool> build(String sessionId) async => false;
}

Widget _fixturePage() => ProviderScope(
  overrides: [
    sessionsProvider.overrideWith(
      (ref, eventId) async => _fixtureSessions
          .where((session) => session.eventId == eventId)
          .toList(growable: false),
    ),
    sessionRelatedInfoProvider.overrideWith((ref, session) async {
      return SessionRelatedInfo(
        room: session.roomId == null ? null : _fixtureRooms[session.roomId],
        speaker: session.speakerId == null
            ? null
            : _fixtureSpeakers[session.speakerId],
      );
    }),
    savedSessionControllerProvider.overrideWith(
      _FixtureSavedSessionController.new,
    ),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const SessionsPage(eventId: 'fixture-event-07'),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets(
    'screen 07 sessions list renders production page with local fixture',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_fixturePage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(SessionsPage), findsOneWidget);
      expect(find.text('جلسات المؤتمر'), findsOneWidget);
      expect(find.text('الابتكار في تجربة حضور الفعاليات'), findsOneWidget);
      expect(find.text('د. ليان أحمد'), findsWidgets);
      expect(find.text('القاعة الرئيسية'), findsWidgets);
      expect(find.text('كاميرا فعلية'), findsNothing);

      await expectLater(
        find.byType(SessionsPage),
        matchesGoldenFile('../goldens/visual_screen_07.png'),
      );
    },
  );
}
