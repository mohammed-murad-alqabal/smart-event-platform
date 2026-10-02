import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';


import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/app/local_app_data.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../../lib/features/events/presentation/pages/event_details_page.dart';
import '../../lib/features/events/domain/entities/event.dart';
import '../../lib/features/program/domain/entities/session.dart';
import '../../lib/features/program/presentation/pages/sessions_page.dart';
import '../helpers/database_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalAppData data;
  late User participant;
  late Event event;
  late Session session;
  final eventId = 'integration-event';
  final sessionId = 'integration-session';

  setUp(() async {
    final database = await openTestDatabase();
    data = LocalAppData.testing(database);
    participant = User(id: 'integration-user', name: 'مشارك التكامل', email: 'integration@example.test', role: 'participant', createdAt: DateTime.now().toUtc());
    final now = DateTime.now().toUtc();
    await database.insert('users', {'id': participant.id, 'name': participant.name, 'email': participant.email, 'role': participant.role, 'created_at': participant.createdAt.toIso8601String()});
    await database.insert('events', {'id': eventId, 'organizer_id': participant.id, 'title': 'فعالية اختبار التكامل', 'description': 'فعالية محلية لاختبار UI وSQLite.', 'starts_at': now.add(const Duration(days: 1)).toIso8601String(), 'ends_at': now.add(const Duration(days: 1, hours: 4)).toIso8601String(), 'registration_closes_at': now.add(const Duration(hours: 12)).toIso8601String(), 'location': 'مختبر الاختبار', 'capacity': 25, 'status': 'active', 'created_at': now.toIso8601String()});
    await database.insert('sessions', {'id': sessionId, 'event_id': eventId, 'title': 'جلسة التكامل المحلي', 'description': 'جلسة لاختبار الحفظ في SQLite.', 'starts_at': now.add(const Duration(days: 1, hours: 1)).toIso8601String(), 'ends_at': now.add(const Duration(days: 1, hours: 2)).toIso8601String()});
    event = (await data.events.findById(eventId))!;
    session = (await data.sessions.findById(sessionId))!;
  });

  Widget harness(Widget child) => ProviderScope(overrides: [localAppDataProvider.overrideWith((ref) async => data), currentUserProvider.overrideWith((ref) async => participant), eventProvider(eventId).overrideWith((ref) async => event), sessionsProvider(eventId).overrideWith((ref) async => [session])], child: MaterialApp(theme: AppTheme.light(), home: child));

  Future<void> render(WidgetTester tester) async {
    for (var index = 0; index < 10; index++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('يسجل المشارك من الواجهة ويحفظ التسجيل والتذكرة في طابور SQLite', (tester) async {
    await tester.pumpWidget(harness(EventDetailsPage(eventId: eventId)));
    await render(tester);
    expect(find.text('فعالية اختبار التكامل'), findsOneWidget);
    await tester.tap(find.text('التسجيل في الفعالية'));
    await render(tester);

    expect(find.textContaining('تم التسجيل محلياً'), findsOneWidget);
    expect(await data.currentTicket(participant.id), isNotNull);
    expect(await data.syncQueue.pendingCount(), 2);
    final operations = await data.syncQueue.pending();
    expect(operations.map((item) => item.entityType), containsAll(<String>['registration', 'ticket']));
  });

  testWidgets('يحفظ المشارك الجلسة من الواجهة ويضيف عملية إلى الطابور', (tester) async {
    await tester.pumpWidget(harness(SessionsPage(eventId: eventId)));
    await render(tester);
    expect(find.text('جلسة التكامل المحلي'), findsOneWidget);
    await tester.tap(find.byTooltip('حفظ الجلسة'));
    await render(tester);

    expect(await data.isSessionSavedForUser(userId: participant.id, sessionId: sessionId), isTrue);
    expect(await data.syncQueue.pendingCount(), 1);
    final operation = (await data.syncQueue.pending()).single;
    expect(operation.entityType, 'saved_session');
    expect(operation.entityId, 'saved-${participant.id}-$sessionId');
  });

  testWidgets('يبقي التغييرات المحلية عند تعذر المزامنة البعيدة', (tester) async {
    await tester.pumpWidget(harness(EventDetailsPage(eventId: eventId)));
    await render(tester);
    await tester.tap(find.text('التسجيل في الفعالية'));
    await render(tester);

    final snapshot = await data.syncManager.synchronize();
    expect(snapshot.pendingCount, 2);
    expect(snapshot.availability.name, 'failed');
    expect(snapshot.lastError, contains('غير مفعلة'));
    expect((await data.syncQueue.pending()).every((item) => item.status.name == 'failed'), isTrue);
  });
}
