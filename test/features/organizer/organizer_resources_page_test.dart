import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/app/app_theme.dart';
import '../../../lib/features/events/domain/entities/event.dart';
import '../../../lib/features/organizer/presentation/pages/organizer_resources_page.dart';
import '../../../lib/features/organizer/presentation/pages/organizer_sessions_page.dart';
import '../../../lib/features/program/domain/entities/room.dart';
import '../../../lib/features/program/domain/entities/session.dart';
import '../../../lib/features/program/domain/entities/speaker.dart';

const _eventId = 'widget-resources-event';
final _event = Event(
  id: _eventId,
  organizerId: 'organizer-1',
  title: 'فعالية الاختبار',
  description: '',
  startsAt: DateTime(2026, 1, 1, 9),
  endsAt: DateTime(2026, 1, 1, 17),
  location: 'المركز',
  capacity: 100,
  status: 'active',
  createdAt: DateTime(2025),
);

Widget _resourcesFixture() => ProviderScope(
  overrides: [
    organizerRoomsProvider(_eventId).overrideWith((ref) async => const []),
    organizerSpeakersProvider(_eventId).overrideWith((ref) async => const []),
  ],
  child: MaterialApp(
    theme: AppTheme.light(),
    home: const OrganizerResourcesPage(eventId: _eventId),
  ),
);

Widget _sessionsFixture() => ProviderScope(
  overrides: [
    eventProvider(_eventId).overrideWith((ref) async => _event),
    organizerSessionsProvider(_eventId)
        .overrideWith((ref) async => <Session>[]),
    organizerRoomsProvider(_eventId).overrideWith((ref) async => <Room>[]),
    organizerSpeakersProvider(_eventId)
        .overrideWith((ref) async => <Speaker>[]),
  ],
  child: MaterialApp(
    theme: AppTheme.light(),
    home: const OrganizerSessionsPage(eventId: _eventId),
  ),
);

void main() {
  testWidgets('يعرض حالة الفراغ وأزرار إضافة الموارد', (tester) async {
    await tester.pumpWidget(_resourcesFixture());
    await tester.pumpAndSettle();

    expect(find.text('لا توجد قاعات'), findsOneWidget);
    expect(find.text('إضافة قاعة'), findsOneWidget);
    expect(find.text('المتحدثون'), findsOneWidget);
  });

  testWidgets('يعرض مدخل إدارة الموارد من شاشة الجلسات', (tester) async {
    await tester.pumpWidget(_sessionsFixture());
    await tester.pumpAndSettle();

    expect(find.text('الموارد'), findsOneWidget);
  });
}
