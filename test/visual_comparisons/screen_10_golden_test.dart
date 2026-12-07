import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/app/local_app_data.dart';
import '../../lib/features/events/domain/entities/event.dart';
import '../../lib/features/program/domain/entities/session.dart';
import '../../lib/features/program/presentation/pages/session_details_page.dart';
import '../helpers/load_app_fonts.dart';

final _session = Session(
  id: 'session-golden-10',
  eventId: 'event-golden-10',
  title: 'تطبيقات الذكاء الاصطناعي في التعليم',
  description: 'تتناول هذه الجلسة أحدث أساليب توظيف تقنيات التعلم الآلي والذكاء الاصطناعي في تحسين تجربة التعليم ورفع كفاءة العملية التعليمية.',
  startsAt: DateTime.utc(2026, 11, 25, 10),
  endsAt: DateTime.utc(2026, 11, 25, 11),
  maxAttendees: 80,
);

final _event = Event(
  id: 'event-golden-10',
  organizerId: 'organizer-golden-10',
  title: 'مؤتمر التعليم الذكي',
  description: 'فعالية fixture محلية لاختبار العرض المرئي.',
  startsAt: DateTime.utc(2026, 11, 25, 9),
  endsAt: DateTime.utc(2026, 11, 25, 17),
  location: 'قاعة 201',
  capacity: 300,
  status: 'active',
  isPublished: true,
  createdAt: DateTime.utc(2026, 1, 1),
);

class _FakeSavedSessionController extends SavedSessionController {
  @override
  Future<bool> build(String sessionId) async => false;
}

Widget _testApp() => ProviderScope(
  overrides: [
    participantSessionDetailProvider(_session.id)
        .overrideWith((ref) async => _session),
    eventProvider(_session.eventId).overrideWith((ref) async => _event),
    sessionRatingStatusProvider(
      _session.id,
    ).overrideWith((ref) async => const SessionRatingStatus(hasAttended: true)),
    savedSessionControllerProvider.overrideWith(
      _FakeSavedSessionController.new,
    ),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    theme: AppTheme.light(),
    home: SessionDetailsPage(session: _session),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets('screen 10 session details rating uses the production page', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    expect(find.byType(SessionDetailsPage), findsOneWidget);
    expect(find.text('تفاصيل الجلسة'), findsOneWidget);
    expect(find.text(_session.title), findsOneWidget);
    expect(find.text('قيّم الجلسة'), findsOneWidget);
    expect(find.text('إضافة إلى جدولي'), findsOneWidget);

    await expectLater(
      find.byType(SessionDetailsPage),
      matchesGoldenFile('../goldens/visual_screen_10.png'),
    );
  });
}
