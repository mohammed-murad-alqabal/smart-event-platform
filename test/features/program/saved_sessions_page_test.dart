import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/app/router/app_routes.dart';
import '../../../lib/features/events/data/models/event_model.dart';
import '../../../lib/features/program/domain/entities/session.dart';
import '../../../lib/features/program/presentation/pages/saved_sessions_page.dart';

void main() {
  testWidgets('تعرض الجلسة المحفوظة وتفتح تفاصيل الجلسة الصحيحة', (
    tester,
  ) async {
    final session = Session(
      id: 'session-one',
      eventId: 'event-one',
      title: 'جلسة محفوظة',
      description: 'وصف',
      startsAt: DateTime.utc(2026, 12, 1, 10),
      endsAt: DateTime.utc(2026, 12, 1, 11),
    );
    final event = EventModel(
      id: 'event-one',
      organizerId: 'organizer-one',
      title: 'فعالية اختبارية',
      description: 'وصف',
      startsAt: DateTime.utc(2026, 12, 1, 9),
      endsAt: DateTime.utc(2026, 12, 1, 17),
      location: 'قاعة الاختبار',
      capacity: 50,
      status: 'active',
      createdAt: DateTime.utc(2026, 1, 1),
    );
    String? routeName;
    Object? routeArguments;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          savedSessionsProvider.overrideWith(
            (ref) async => [
              SavedSessionListItem(session: session, event: event),
            ],
          ),
        ],
        child: MaterialApp(
          home: const SavedSessionsPage(),
          onGenerateRoute: (settings) {
            routeName = settings.name;
            routeArguments = settings.arguments;
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const Scaffold(body: Text('تفاصيل الجلسة')),
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('جلسة محفوظة'), findsOneWidget);
    expect(find.text('فعالية اختبارية'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'تفاصيل الجلسة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(routeName, AppRoutes.sessionDetails);
    expect(routeArguments, same(session));
  });
}
