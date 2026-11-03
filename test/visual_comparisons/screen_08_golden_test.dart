import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/app/local_app_data.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../../lib/features/design/presentation/pages/live_design_pages.dart';
import '../../lib/features/events/domain/entities/event.dart';
import '../../lib/features/tickets/data/models/ticket_model.dart';
import '../helpers/load_app_fonts.dart';

/// Visual fixture for screen 08. It intentionally uses the production route
/// widget and fixed local provider values; it is not a device/camera test.
Widget _screen08Fixture() {
  final ticket = TicketModel(
    id: 'ticket-screen-08',
    registrationId: 'registration-screen-08',
    qrNonce: 'screen-08-fixed-qr-nonce',
    issuedAt: DateTime(2026, 5, 1, 9),
    status: 'issued',
  );
  final event = Event(
    id: 'event-screen-08',
    organizerId: 'organizer-screen-08',
    title: 'مؤتمر الذكاء الاصطناعي',
    description: 'فعالية اختبارية للشارة الرقمية',
    startsAt: DateTime(2099, 5, 25, 10),
    endsAt: DateTime(2099, 5, 25, 18),
    location: 'مركز المؤتمرات',
    capacity: 500,
    status: 'active',
    createdAt: DateTime(2026, 1, 1),
  );
  final user = User(
    id: 'user-screen-08',
    name: 'صالح عبده',
    email: 'screen08@example.test',
    role: 'participant',
    createdAt: DateTime(2026, 1, 1),
  );

  return ProviderScope(
    overrides: [
      currentUserProvider.overrideWith((ref) async => user),
      currentTicketsProvider.overrideWith((ref) async => [ticket]),
      ticketEventProvider(ticket).overrideWith((ref) async => event),
      participantAttendanceProvider.overrideWith(
        (ref) async => <ParticipantAttendanceRecord>[],
      ),
    ],
    child: MaterialApp(theme: AppTheme.light(), home: const DigitalBadgePage()),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets(
    'screen 08 digital badge golden uses production page and fixed local fixture',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_screen08Fixture());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(DigitalBadgePage), findsOneWidget);
      expect(find.text('صالح عبده'), findsOneWidget);
      expect(find.text('مؤتمر الذكاء الاصطناعي'), findsOneWidget);
      expect(find.text('رمز الدخول الرقمي'), findsOneWidget);

      await expectLater(
        find.byType(DigitalBadgePage),
        matchesGoldenFile('../goldens/visual_screen_08.png'),
      );
    },
  );
}
