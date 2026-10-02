import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/local_app_data.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../helpers/database_test_support.dart';

void main() {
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
      'description': 'فعالية محلية لاختبار SQLite والمزامنة.',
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

  test('يربط التسجيل المحلي بالتذكرة وطابور المزامنة', () async {
    final ticket = await data.registerForEvent(
      eventId: eventId,
      userId: participant.id,
    );

    expect(ticket.registrationId, 'registration-$eventId-${participant.id}');
    expect(await data.currentTicket(participant.id), isNotNull);
    expect(await data.syncQueue.pendingCount(), 2);
    expect(
      (await data.syncQueue.pending()).map((item) => item.entityType),
      containsAll(<String>['registration', 'ticket']),
    );
  });

  test('يحفظ الجلسة محلياً ويضيفها إلى طابور المزامنة', () async {
    await data.saveSessionForUser(
      userId: participant.id,
      sessionId: sessionId,
    );

    expect(
      await data.isSessionSavedForUser(
        userId: participant.id,
        sessionId: sessionId,
      ),
      isTrue,
    );
    expect(await data.syncQueue.pendingCount(), 1);
    final operation = (await data.syncQueue.pending()).single;
    expect(operation.entityType, 'saved_session');
    expect(operation.entityId, 'saved-${participant.id}-$sessionId');
  });

  test('يبقي التغييرات المحلية عند تعذر المزامنة البعيدة', () async {
    await data.registerForEvent(
      eventId: eventId,
      userId: participant.id,
    );

    final snapshot = await data.syncManager.synchronize();

    expect(snapshot.pendingCount, 2);
    expect(snapshot.availability.name, 'failed');
    expect(snapshot.lastError, contains('غير مفعلة'));
    final statuses = (await data.syncQueue.pending())
        .map((item) => item.status.name)
        .toList();
    expect(statuses, contains('failed'));
    expect(statuses, contains('pending'));
  });
}
