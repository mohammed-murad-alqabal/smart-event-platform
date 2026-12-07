import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/local_app_data.dart';
import '../../lib/core/database/database_constants.dart';
import '../helpers/database_test_support.dart';

void main() {
  test(
    'ينشئ التسجيل والتذكرة معاً ويمنع تجاوز السعة في قاعدة الجهاز',
    () async {
      final database = await openTestDatabase();
      final data = LocalAppData.testing(database);
      final now = DateTime.now().toUtc();
      await database.insert(
        DatabaseConstants.users,
        userValues(id: 'organizer-1', role: 'organizer'),
      );
      await database.insert(
        DatabaseConstants.users,
        userValues(id: 'participant-1'),
      );
      await database.insert(
        DatabaseConstants.users,
        userValues(id: 'participant-2'),
      );
      await database.insert(DatabaseConstants.events, {
        ...eventValues(id: 'local-event', organizerId: 'organizer-1'),
        'starts_at': now.add(const Duration(days: 2)).toIso8601String(),
        'ends_at': now.add(const Duration(days: 2, hours: 3)).toIso8601String(),
        'registration_closes_at': now
            .add(const Duration(days: 1))
            .toIso8601String(),
        'capacity': 1,
        'is_published': 1,
      });

      final first = await data.registerForEvent(
        eventId: 'local-event',
        userId: 'participant-1',
      );
      expect(first.status, 'issued');
      expect(base64Url.decode(first.qrNonce), hasLength(32));

      final repeated = await data.registerForEvent(
        eventId: 'local-event',
        userId: 'participant-1',
      );
      expect(repeated.id, first.id);
      expect(await data.activeRegistrationCount('local-event'), 1);

      await expectLater(
        data.registerForEvent(eventId: 'local-event', userId: 'participant-2'),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('اكتملت سعة الفعالية'),
          ),
        ),
      );
      expect(
        await database.query(DatabaseConstants.registrations),
        hasLength(1),
      );
      expect(await database.query(DatabaseConstants.tickets), hasLength(1));

      await data.cancelRegistration(
        eventId: 'local-event',
        userId: 'participant-1',
      );
      final second = await data.registerForEvent(
        eventId: 'local-event',
        userId: 'participant-2',
      );
      expect(second.status, 'issued');
      expect(second.id, isNot(first.id));
      expect(await data.activeRegistrationCount('local-event'), 1);
      expect(
        await database.query(DatabaseConstants.registrations),
        hasLength(2),
      );
      expect(await database.query(DatabaseConstants.tickets), hasLength(2));
      expect(
        (await database.findById(
          DatabaseConstants.tickets,
          first.id,
        ))?['status'],
        'cancelled',
      );
    },
  );

  test('يرفض التسجيل في فعالية غير متاحة للمشاركين على الجهاز', () async {
    final database = await openTestDatabase();
    final data = LocalAppData.testing(database);
    final now = DateTime.now().toUtc();
    await database.insert(
      DatabaseConstants.users,
      userValues(id: 'organizer-1', role: 'organizer'),
    );
    await database.insert(
      DatabaseConstants.users,
      userValues(id: 'participant-1'),
    );
    await database.insert(DatabaseConstants.events, {
      ...eventValues(id: 'hidden-event', organizerId: 'organizer-1'),
      'starts_at': now.add(const Duration(days: 2)).toIso8601String(),
      'ends_at': now.add(const Duration(days: 2, hours: 3)).toIso8601String(),
      'is_published': 0,
    });

    await expectLater(
      data.registerForEvent(eventId: 'hidden-event', userId: 'participant-1'),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('غير متاحة للمشاركين'),
        ),
      ),
    );
    expect(await database.query(DatabaseConstants.registrations), isEmpty);
    expect(await database.query(DatabaseConstants.tickets), isEmpty);
  });
}
