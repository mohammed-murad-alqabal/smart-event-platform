import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/app/app_theme.dart';
import '../../../lib/features/events/domain/entities/event.dart';
import '../../../lib/features/events/data/repositories/public_event_gateway.dart';
import '../../../lib/features/organizer/domain/organizer_management_service.dart';
import '../../../lib/features/organizer/presentation/pages/organizer_attendees_page.dart';

void main() {
  testWidgets('published event shows only aggregate registration counts', (
    tester,
  ) async {
    final start = DateTime.utc(2030, 5, 1, 10);
    final event = Event(
      id: 'published-event',
      organizerId: 'organizer-owner',
      title: 'فعالية منشورة',
      description: 'اختبار الخصوصية',
      startsAt: start,
      endsAt: start.add(const Duration(hours: 2)),
      location: 'القاعة',
      capacity: 30,
      isPublished: true,
      status: 'active',
      createdAt: DateTime.utc(2026, 1, 1),
    );
    final attendee = OrganizerAttendee(
      userId: 'private-user',
      name: 'اسم خاص لا يجب أن يظهر',
      email: 'private@example.test',
      eventId: 'published-event',
      eventTitle: 'فعالية منشورة',
      registeredAt: DateTime.utc(2026, 1, 1),
      ticketStatus: 'issued',
      attendedSessions: 0,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          organizerEventsProvider.overrideWith((ref) async => [event]),
          organizerAttendeesProvider(event.id)
              .overrideWith((ref) async => [attendee]),
          organizerPublicEventSummaryProvider(event.id).overrideWith(
            (ref) async => const OrganizerEventSummary(
              eventId: 'published-event',
              capacity: 30,
              registeredCount: 12,
              remainingCapacity: 18,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: OrganizerAttendeesPage(
              initialEventId: 'published-event',
              embedded: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('إجمالي المسجلين'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('المقاعد المتبقية'), findsOneWidget);
    expect(find.text('18'), findsOneWidget);
    expect(find.text('اسم خاص لا يجب أن يظهر'), findsNothing);
    expect(find.text('private@example.test'), findsNothing);
    expect(find.text('تصدير CSV المحلي'), findsNothing);
    expect(find.text('PDF بطاقات التذاكر'), findsNothing);
  });
}
