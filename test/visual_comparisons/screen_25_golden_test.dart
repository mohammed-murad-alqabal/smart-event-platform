import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/app/local_app_data.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../../lib/features/events/domain/entities/event.dart';
import '../../lib/features/tickets/data/models/ticket_model.dart';
import '../../lib/features/tickets/presentation/pages/my_tickets_page.dart';
import '../helpers/load_app_fonts.dart';

/// Explicit local fixture for screen 25. It is not a device, camera, or
/// permissions test; no Firebase, network, SQLite, or platform state is used.
Widget _screen25Fixture() {
  final activeTicket = TicketModel(
    id: 'ticket-screen-25-active',
    registrationId: 'registration-screen-25-active',
    qrNonce: 'screen-25-fixed-active-qr-nonce',
    issuedAt: DateTime(2026, 5, 1, 9),
    status: 'issued',
  );
  final pastTicket = TicketModel(
    id: 'ticket-screen-25-past',
    registrationId: 'registration-screen-25-past',
    qrNonce: 'screen-25-fixed-past-qr-nonce',
    issuedAt: DateTime(2026, 2, 1, 9),
    status: 'expired',
  );
  final activeEvent = Event(
    id: 'event-screen-25-active',
    organizerId: 'organizer-screen-25',
    title: 'مؤتمر الذكاء الاصطناعي',
    description: 'فعالية اختبارية لتذكرة الشاشة 25',
    startsAt: DateTime(2099, 5, 25, 9),
    endsAt: DateTime(2099, 5, 25, 18),
    location: 'مركز المؤتمرات — القاعة الرئيسية',
    capacity: 500,
    status: 'active',
    createdAt: DateTime(2026, 1, 1),
  );
  final pastEvent = Event(
    id: 'event-screen-25-past',
    organizerId: 'organizer-screen-25',
    title: 'ملتقى الابتكار',
    description: 'فعالية سابقة لاختبار بطاقة التذكرة',
    startsAt: DateTime(2026, 2, 10, 10),
    endsAt: DateTime(2026, 2, 10, 17),
    location: 'قاعة الابتكار',
    capacity: 250,
    status: 'ended',
    createdAt: DateTime(2026, 1, 1),
  );
  final user = User(
    id: 'user-screen-25-fixture',
    name: 'صالح عبده',
    email: 'screen25@example.test',
    role: 'participant',
    createdAt: DateTime(2026, 1, 1),
  );

  return ProviderScope(
    overrides: [
      currentUserProvider.overrideWith((ref) async => user),
      currentTicketsProvider.overrideWith(
        (ref) async => [activeTicket, pastTicket],
      ),
      ticketEventProvider(activeTicket)
          .overrideWith((ref) async => activeEvent),
      ticketEventProvider(pastTicket).overrideWith((ref) async => pastEvent),
      participantAttendanceProvider.overrideWith(
        (ref) async => <ParticipantAttendanceRecord>[],
      ),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const MyTicketsPage(),
    ),
  );
}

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

  testWidgets('screen 25 My tickets production page golden', (tester) async {
    _useReferenceViewport(tester);
    await tester.pumpWidget(_screen25Fixture());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byType(MyTicketsPage), findsOneWidget);
    expect(find.text('تذاكر نشطة'), findsOneWidget);
    expect(find.text('فعاليات سابقة'), findsOneWidget);
    expect(find.text('مؤتمر الذكاء الاصطناعي'), findsOneWidget);
    expect(find.text('ملتقى الابتكار'), findsOneWidget);
    expect(find.text('رمز الدخول الرقمي'), findsOneWidget);

    await expectLater(
      find.byType(MyTicketsPage),
      matchesGoldenFile('../goldens/visual_screen_25.png'),
    );
  });
}
