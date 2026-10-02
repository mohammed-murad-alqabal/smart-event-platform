import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/app/local_app_data.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../helpers/database_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalAppData data;
  late User participant;
  const eventId = 'integration-event';
  const sessionId = 'integration-session';

  setUp(() async {
    final database = await openTestDatabase();
    data = LocalAppData.testing(database);
    participant = User(
      id: 'integration-user',
      name: 'مشارك التكامل',
      email: 'integration@example.test',
      role: 'participant',
      createdAt: DateTime.now().toUtc(),
    );
    final now = DateTime.now().toUtc();
    await database.insert('users', {
      'id': participant.id,
      'name': participant.name,
      'email': participant.email,
      'role': participant.role,
      'created_at': participant.createdAt.toIso8601String(),
    });
    await database.insert('events', {
      'id': eventId,
      'organizer_id': participant.id,
      'title': 'فعالية اختبار التكامل',
      'description': 'فعالية محلية لاختبار UI وSQLite.',
      'starts_at': now.add(const Duration(days: 1)).toIso8601String(),
      'ends_at': now.add(const Duration(days: 1, hours: 4)).toIso8601String(),
      'registration_closes_at': now.add(const Duration(hours: 12)).toIso8601String(),
      'location': 'مختبر الاختبار',
      'capacity': 25,
      'status': 'active',
      'created_at': now.toIso8601String(),
    });
    await database.insert('sessions', {
      'id': sessionId,
      'event_id': eventId,
      'title': 'جلسة التكامل المحلي',
      'description': 'جلسة لاختبار الحفظ في SQLite.',
      'starts_at': now.add(const Duration(days: 1, hours: 1)).toIso8601String(),
      'ends_at': now.add(const Duration(days: 1, hours: 2)).toIso8601String(),
    });
  });

  Widget harness(Widget child) => ProviderScope(
        overrides: [
          localAppDataProvider.overrideWith((ref) async => data),
          currentUserProvider.overrideWith((ref) async => participant),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: child),
      );

  Future<void> render(WidgetTester tester) async {
    for (var index = 0; index < 10; index++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('يسجل المشارك من واجهة Controller ويحفظ التسجيل والتذكرة في طابور SQLite', (tester) async {
    await tester.pumpWidget(harness(const RegistrationProbe(eventId: eventId)));
    await render(tester);
    expect(find.text('التسجيل في الفعالية'), findsOneWidget);
    await tester.tap(find.text('التسجيل في الفعالية'));
    await render(tester);

    expect(find.text('تم التسجيل محلياً'), findsOneWidget);
    expect(await data.currentTicket(participant.id), isNotNull);
    expect(await data.syncQueue.pendingCount(), 2);
    final operations = await data.syncQueue.pending();
    expect(operations.map((item) => item.entityType), containsAll(<String>['registration', 'ticket']));
  });

  testWidgets('يحفظ المشارك الجلسة من واجهة Controller ويضيف عملية إلى الطابور', (tester) async {
    await tester.pumpWidget(harness(const SavedSessionProbe(sessionId: sessionId)));
    await render(tester);
    expect(find.byTooltip('حفظ الجلسة'), findsOneWidget);
    await tester.tap(find.byTooltip('حفظ الجلسة'));
    await render(tester);

    expect(await data.isSessionSavedForUser(userId: participant.id, sessionId: sessionId), isTrue);
    expect(await data.syncQueue.pendingCount(), 1);
    final operation = (await data.syncQueue.pending()).single;
    expect(operation.entityType, 'saved_session');
    expect(operation.entityId, 'saved-${participant.id}-$sessionId');
  });

  testWidgets('يبقي التغييرات المحلية عند تعذر المزامنة البعيدة', (tester) async {
    await tester.pumpWidget(harness(const RegistrationProbe(eventId: eventId)));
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

class RegistrationProbe extends ConsumerWidget {
  const RegistrationProbe({required this.eventId, super.key});
  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(registrationControllerProvider(eventId));
    return Scaffold(
      body: Center(
        child: state.when(
          loading: () => const CircularProgressIndicator(),
          error: (error, _) => Text('خطأ: $error'),
          data: (ticket) => ticket == null
              ? ElevatedButton(
                  onPressed: () => ref.read(registrationControllerProvider(eventId).notifier).register(),
                  child: const Text('التسجيل في الفعالية'),
                )
              : const Text('تم التسجيل محلياً'),
        ),
      ),
    );
  }
}

class SavedSessionProbe extends ConsumerWidget {
  const SavedSessionProbe({required this.sessionId, super.key});
  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(savedSessionControllerProvider(sessionId));
    return Scaffold(
      body: Center(
        child: state.when(
          loading: () => const CircularProgressIndicator(),
          error: (error, _) => Text('خطأ: $error'),
          data: (saved) => IconButton(
            tooltip: saved ? 'إزالة الجلسة' : 'حفظ الجلسة',
            onPressed: () => ref.read(savedSessionControllerProvider(sessionId).notifier).toggle(),
            icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border),
          ),
        ),
      ),
    );
  }
}
