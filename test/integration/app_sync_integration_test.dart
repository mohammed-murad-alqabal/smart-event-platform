import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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

  setUpAll(() async {
    data = LocalAppData.testing(await openTestDatabase());
  });

  setUp(() async {
    final database = data.database;
    for (final table in ['attendance', 'tickets', 'registrations', 'saved_sessions', 'session_ratings', 'sessions', 'events', 'users', 'sync_operations', 'sync_metadata']) {
      await database.delete(table, where: '1 = ?', whereArgs: [1]);
    }
    participant = User(id: 'integration-user', name: 'مشارك التكامل', email: 'integration@example.test', role: 'participant', createdAt: DateTime.now().toUtc());
    final now = DateTime.now().toUtc();
    await database.insert('users', {'id': participant.id, 'name': participant.name, 'email': participant.email, 'role': participant.role, 'created_at': participant.createdAt.toIso8601String()});
    await database.insert('events', {'id': eventId, 'organizer_id': participant.id, 'title': 'فعالية اختبار التكامل', 'description': 'فعالية محلية لاختبار UI وSQLite.', 'starts_at': now.add(const Duration(days: 1)).toIso8601String(), 'ends_at': now.add(const Duration(days: 1, hours: 4)).toIso8601String(), 'registration_closes_at': now.add(const Duration(hours: 12)).toIso8601String(), 'location': 'مختبر الاختبار', 'capacity': 25, 'status': 'active', 'created_at': now.toIso8601String()});
    await database.insert('sessions', {'id': sessionId, 'event_id': eventId, 'title': 'جلسة التكامل المحلي', 'description': 'جلسة لاختبار الحفظ في SQLite.', 'starts_at': now.add(const Duration(days: 1, hours: 1)).toIso8601String(), 'ends_at': now.add(const Duration(days: 1, hours: 2)).toIso8601String()});
  });

  Widget harness(Widget child) => MaterialApp(theme: AppTheme.light(), home: child);

  Future<void> render(WidgetTester tester) async => tester.pump();

  testWidgets('يسجل المشارك من واجهة UI ويحفظ التسجيل والتذكرة في طابور SQLite', (tester) async {
    await tester.pumpWidget(harness(RegistrationProbe(data: data, eventId: eventId, userId: participant.id)));
    await render(tester);
    expect(find.text('التسجيل في الفعالية'), findsOneWidget);
    await tester.tap(find.text('التسجيل في الفعالية'));
    await render(tester);
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('تم التسجيل محلياً'), findsOneWidget);
    expect(await data.currentTicket(participant.id), isNotNull);
    expect(await data.syncQueue.pendingCount(), 2);
    final operations = await data.syncQueue.pending();
    expect(operations.map((item) => item.entityType), containsAll(<String>['registration', 'ticket']));
  });

  testWidgets('يحفظ المشارك الجلسة من واجهة UI ويضيف عملية إلى الطابور', (tester) async {
    await tester.pumpWidget(harness(SavedSessionProbe(data: data, sessionId: sessionId, userId: participant.id)));
    await render(tester);
    expect(find.byTooltip('حفظ الجلسة'), findsOneWidget);
    await tester.tap(find.byTooltip('حفظ الجلسة'));
    await render(tester);
    await tester.pump(const Duration(milliseconds: 100));

    expect(await data.isSessionSavedForUser(userId: participant.id, sessionId: sessionId), isTrue);
    expect(await data.syncQueue.pendingCount(), 1);
    final operation = (await data.syncQueue.pending()).single;
    expect(operation.entityType, 'saved_session');
    expect(operation.entityId, 'saved-${participant.id}-$sessionId');
  });

  testWidgets('يبقي التغييرات المحلية عند تعذر المزامنة البعيدة', (tester) async {
    await tester.pumpWidget(harness(RegistrationProbe(data: data, eventId: eventId, userId: participant.id)));
    await render(tester);
    await tester.tap(find.text('التسجيل في الفعالية'));
    await render(tester);
    await tester.pump(const Duration(milliseconds: 100));

    final snapshot = await data.syncManager.synchronize();
    expect(snapshot.pendingCount, 2);
    expect(snapshot.availability.name, 'failed');
    expect(snapshot.lastError, contains('غير مفعلة'));
    expect((await data.syncQueue.pending()).every((item) => item.status.name == 'failed'), isTrue);
  });
}

class RegistrationProbe extends StatefulWidget {
  const RegistrationProbe({required this.data, required this.eventId, required this.userId, super.key});
  final LocalAppData data;
  final String eventId;
  final String userId;

  @override
  State<RegistrationProbe> createState() => _RegistrationProbeState();
}

class _RegistrationProbeState extends State<RegistrationProbe> {
  bool loading = false;
  bool registered = false;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: loading
              ? const CircularProgressIndicator()
              : registered
                  ? const Text('تم التسجيل محلياً')
                  : ElevatedButton(onPressed: _register, child: const Text('التسجيل في الفعالية')),
        ),
      );

  Future<void> _register() async {
    setState(() => loading = true);
    await widget.data.registerForEvent(eventId: widget.eventId, userId: widget.userId);
    if (mounted) setState(() { loading = false; registered = true; });
  }
}

class SavedSessionProbe extends StatefulWidget {
  const SavedSessionProbe({required this.data, required this.sessionId, required this.userId, super.key});
  final LocalAppData data;
  final String sessionId;
  final String userId;

  @override
  State<SavedSessionProbe> createState() => _SavedSessionProbeState();
}

class _SavedSessionProbeState extends State<SavedSessionProbe> {
  bool saved = false;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: IconButton(
            tooltip: saved ? 'إزالة الجلسة' : 'حفظ الجلسة',
            onPressed: () async {
              await widget.data.saveSessionForUser(userId: widget.userId, sessionId: widget.sessionId);
              if (mounted) setState(() => saved = true);
            },
            icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border),
          ),
        ),
      );
}
