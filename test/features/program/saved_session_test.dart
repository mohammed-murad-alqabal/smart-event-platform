import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/local_app_data.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('يحفظ الجلسة ويقرأها ثم يزيلها دون تكرار', () async {
    final database = await openTestDatabase();
    await database.insert(
      'users',
      userValues(id: 'organizer-1', role: 'organizer'),
    );
    await database.insert('users', userValues(id: 'participant-1'));
    await database.insert(
      'events',
      eventValues(id: 'event-1', organizerId: 'organizer-1'),
    );
    await database.insert('sessions', {
      'id': 'session-1',
      'event_id': 'event-1',
      'title': 'جلسة محفوظة',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    final data = LocalAppData.testing(database);

    expect(
      await data.isSessionSavedForUser(
        userId: 'participant-1',
        sessionId: 'session-1',
      ),
      isFalse,
    );
    await data.saveSessionForUser(
      userId: 'participant-1',
      sessionId: 'session-1',
    );
    await data.saveSessionForUser(
      userId: 'participant-1',
      sessionId: 'session-1',
    );
    expect(
      await data.isSessionSavedForUser(
        userId: 'participant-1',
        sessionId: 'session-1',
      ),
      isTrue,
    );

    await data.removeSavedSessionForUser(
      userId: 'participant-1',
      sessionId: 'session-1',
    );
    expect(
      await data.isSessionSavedForUser(
        userId: 'participant-1',
        sessionId: 'session-1',
      ),
      isFalse,
    );
  });

  test('قائمة المحفوظات معزولة حسب مالك المشارك', () async {
    final database = await openTestDatabase();
    await database.insert(
      'users',
      userValues(id: 'organizer-1', role: 'organizer'),
    );
    await database.insert('users', userValues(id: 'participant-1'));
    await database.insert('users', userValues(id: 'participant-2'));
    await database.insert(
      'events',
      eventValues(id: 'event-1', organizerId: 'organizer-1'),
    );
    await database.insert('sessions', {
      'id': 'session-1',
      'event_id': 'event-1',
      'title': 'جلسة خاصة بالمشارك الأول',
      'description': '',
      'starts_at': '2026-05-01T10:00:00.000Z',
      'ends_at': '2026-05-01T11:00:00.000Z',
    });
    final data = LocalAppData.testing(database);

    await data.saveSessionForUser(
      userId: 'participant-1',
      sessionId: 'session-1',
    );

    expect(
      (await data.savedSessions.listForUser('participant-1')).single.userId,
      'participant-1',
    );
    expect(await data.savedSessions.listForUser('participant-2'), isEmpty);
  });
}
