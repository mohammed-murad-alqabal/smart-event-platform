import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/app/app_theme.dart';
import '../../../lib/features/auth/domain/entities/user.dart';
import '../../../lib/features/events/domain/entities/event.dart';
import '../../../lib/features/organizer/domain/organizer_management_service.dart';
import '../../../lib/features/organizer/presentation/pages/organizer_attendees_page.dart';

void main() {
  testWidgets('يعرض للمُنظّم المشاركين المحليين وخيارات التصدير', (
    tester,
  ) async {
    final start = DateTime.utc(2030, 5, 1, 10);
    final event = Event(
      id: 'published-event',
      organizerId: 'organizer-owner',
      title: 'فعالية منشورة',
      description: 'اختبار القائمة المحلية',
      startsAt: start,
      endsAt: start.add(const Duration(hours: 2)),
      location: 'القاعة',
      capacity: 30,
      isPublished: true,
      status: 'active',
      createdAt: DateTime.utc(2026, 1, 1),
    );
    final attendee = OrganizerAttendee(
      userId: 'local-participant',
      name: 'مشارك محلي',
      email: 'participant@example.test',
      eventId: event.id,
      eventTitle: event.title,
      registeredAt: DateTime.utc(2026, 1, 1),
      ticketStatus: 'issued',
      attendedSessions: 0,
    );
    final organizer = User(
      id: event.organizerId,
      name: 'منظم محلي',
      email: 'organizer@example.test',
      role: 'organizer',
      createdAt: DateTime.utc(2026, 1, 1),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWith((ref) async => organizer),
          organizerEventsProvider.overrideWith((ref) async => [event]),
          organizerAttendeesProvider(event.id)
              .overrideWith((ref) async => [attendee]),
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
    await tester.pumpAndSettle();

    expect(find.text('مشارك محلي'), findsOneWidget);
    expect(find.textContaining('participant@example.test'), findsOneWidget);
    expect(find.text('تصدير CSV المحلي'), findsOneWidget);
    expect(find.text('PDF بطاقات التذاكر'), findsOneWidget);
    expect(find.text('عمليات محلية قيد المعالجة'), findsNothing);
  });
}
