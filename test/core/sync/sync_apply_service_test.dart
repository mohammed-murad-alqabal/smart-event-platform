import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/core/sync/remote_sync_record.dart';
import '../../../lib/core/sync/sync_apply_service.dart';
import '../../helpers/database_test_support.dart';

void main() {
  final serviceClock = DateTime.utc(2026, 11, 3, 12);

  RemoteSyncRecord remote(
    String type,
    String id,
    Map<String, Object?> payload, {
    int minutes = 0,
    String syncId = 'sync-1',
    bool deleted = false,
    String owner = 'user-1',
  }) {
    final updated = serviceClock.add(Duration(minutes: minutes));
    return RemoteSyncRecord(
      documentId: 'doc-$type-$id-$syncId',
      ownerUid: owner,
      entityType: type,
      entityId: id,
      payload: {'id': id, ...payload},
      deleted: deleted,
      updatedAt: updated,
      createdAt: serviceClock,
      syncId: syncId,
    );
  }

  Map<String, Object?> event(
    String id, {
    String organizer = 'user-1',
    String title = 'Remote event',
  }) => {
    'organizer_id': organizer,
    'title': title,
    'description': 'Description',
    'starts_at': '2026-12-01T09:00:00.000Z',
    'ends_at': '2026-12-01T17:00:00.000Z',
    'registration_closes_at': '2026-11-30T23:00:00.000Z',
    'location': 'Hall',
    'latitude': null,
    'longitude': null,
    'organizing_entity': 'Example Foundation',
    'purpose': 'Share research and knowledge.',
    'objectives_json': '["Share knowledge"]',
    'target_audience': 'Students',
    'tracks_json': '["AI"]',
    'country': 'Saudi Arabia',
    'city': 'Riyadh',
    'capacity': 100,
    'event_type': 'conference',
    'room_count': 1,
    'qr_enabled': 1,
    'public_registration_enabled': 1,
    'status': 'active',
    'created_at': '2026-11-01T09:00:00.000Z',
  };

  Map<String, Object?> session(String eventId, {String id = 'session-1'}) => {
    'event_id': eventId,
    'room_id': null,
    'speaker_id': null,
    'title': 'Remote session',
    'description': 'Session description',
    'starts_at': '2026-12-01T10:00:00.000Z',
    'ends_at': '2026-12-01T11:00:00.000Z',
    'max_attendees': 50,
  };

  Future<void> addUser(
    dynamic database, {
    String id = 'user-1',
    String role = 'participant',
  }) async {
    await database.insert(
      DatabaseConstants.users,
      userValues(id: id, role: role),
    );
  }

  test(
    'restores event/session/registration/ticket/contact in dependency order',
    () async {
      final database = await openTestDatabase();
      await addUser(database);
      final service = SyncApplyService(database);
      final records = [
        remote('ticket', 'ticket-1', {
          'registration_id': 'registration-1',
          'qr_nonce': 'nonce-1',
          'issued_at': '2026-11-01T10:00:00.000Z',
          'status': 'issued',
        }),
        remote('contact', 'contact-1', {
          'owner_id': 'user-1',
          'name': 'Contact',
          'company': 'Company',
          'email': 'contact@example.test',
          'phone': '',
          'source': 'manual',
          'consented_at': '2026-11-01T10:00:00.000Z',
          'created_at': '2026-11-01T10:00:00.000Z',
          'updated_at': '2026-11-01T10:00:00.000Z',
        }),
        remote('registration', 'registration-1', {
          'event_id': 'event-1',
          'user_id': 'user-1',
          'created_at': '2026-11-01T10:00:00.000Z',
        }),
        remote('session', 'session-1', session('event-1')),
        remote('event', 'event-1', event('event-1')),
      ];

      final result = await service.apply(ownerUid: 'user-1', records: records);

      expect(result.quarantined, 0);
      expect(
        await database.findById(DatabaseConstants.events, 'event-1'),
        isNotNull,
      );
      final restoredEvent = await database.findById(
        DatabaseConstants.events,
        'event-1',
      );
      expect(restoredEvent?['organizing_entity'], 'Example Foundation');
      expect(restoredEvent?['objectives_json'], '["Share knowledge"]');
      expect(restoredEvent?['tracks_json'], '["AI"]');
      expect(
        await database.findById(DatabaseConstants.sessions, 'session-1'),
        isNotNull,
      );
      expect(
        await database.findById(
          DatabaseConstants.registrations,
          'registration-1',
        ),
        isNotNull,
      );
      expect(
        await database.findById(DatabaseConstants.tickets, 'ticket-1'),
        isNotNull,
      );
      expect(
        await database.findById(
          DatabaseConstants.businessContacts,
          'contact-1',
        ),
        isNotNull,
      );
      expect(await database.query(DatabaseConstants.syncOperations), isEmpty);
    },
  );

  test('quarantines an event with an out-of-range GPS coordinate', () async {
    final database = await openTestDatabase();
    await addUser(database);
    final invalidEvent = event('invalid-event')
      ..['latitude'] = 91.0
      ..['longitude'] = 46.0;

    final result = await SyncApplyService(database).apply(
      ownerUid: 'user-1',
      records: [remote('event', 'invalid-event', invalidEvent)],
    );

    expect(result.quarantined, 1);
    expect(
      await database.findById(DatabaseConstants.events, 'invalid-event'),
      isNull,
    );
  });

  test('rejects a foreign owner before changing the transaction', () async {
    final database = await openTestDatabase();
    await addUser(database);
    final service = SyncApplyService(database);

    await expectLater(
      service.apply(
        ownerUid: 'user-1',
        records: [
          remote(
            'event',
            'foreign-event',
            event('foreign-event', organizer: 'user-2'),
            owner: 'user-2',
          ),
        ],
      ),
      throwsA(isA<SyncApplyOwnershipException>()),
    );
    expect(
      await database.findById(DatabaseConstants.events, 'foreign-event'),
      isNull,
    );
    expect(await database.query(DatabaseConstants.syncMetadata), isEmpty);
  });

  test('is idempotent and never echoes remote records to the outbox', () async {
    final database = await openTestDatabase();
    await addUser(database);
    final service = SyncApplyService(database);
    final record = remote('event', 'event-1', event('event-1'));

    await service.apply(ownerUid: 'user-1', records: [record]);
    final second = await service.apply(ownerUid: 'user-1', records: [record]);

    expect(second.skipped, 1);
    expect(
      (await database.query(
        DatabaseConstants.events,
        where: 'id = ?',
        whereArgs: ['event-1'],
      )),
      hasLength(1),
    );
    expect(await database.query(DatabaseConstants.syncOperations), isEmpty);
  });

  test(
    'quarantines sessions linked to a room or speaker from another event',
    () async {
      final database = await openTestDatabase();
      await addUser(database, role: 'organizer');
      await database.insert(
        DatabaseConstants.events,
        eventValues(id: 'event-one'),
      );
      await database.insert(
        DatabaseConstants.events,
        eventValues(id: 'event-two'),
      );
      await database.insert(DatabaseConstants.rooms, {
        'id': 'room-two',
        'event_id': 'event-two',
        'name': 'قاعة الفعالية الثانية',
        'capacity': 50,
      });
      await database.insert(DatabaseConstants.speakers, {
        'id': 'speaker-two',
        'event_id': 'event-two',
        'name': 'متحدث الفعالية الثانية',
        'bio': '',
      });

      final service = SyncApplyService(database);
      final result = await service.apply(
        ownerUid: 'user-1',
        records: [
          remote('session', 'session-wrong-room', {
            ...session('event-one', id: 'session-wrong-room'),
            'room_id': 'room-two',
          }),
          remote('session', 'session-wrong-speaker', {
            ...session('event-one', id: 'session-wrong-speaker'),
            'speaker_id': 'speaker-two',
          }),
        ],
      );

      expect(result.quarantined, 2);
      expect(
        await database.findById(
          DatabaseConstants.sessions,
          'session-wrong-room',
        ),
        isNull,
      );
      expect(
        await database.findById(
          DatabaseConstants.sessions,
          'session-wrong-speaker',
        ),
        isNull,
      );
    },
  );

  test(
    'backs up a different local row when a newer remote LWW revision wins',
    () async {
      final database = await openTestDatabase();
      await addUser(database);
      await database.insert(
        DatabaseConstants.events,
        eventValues(id: 'event-1'),
      );
      await database.insert(DatabaseConstants.syncMetadata, {
        'key': 'entity-state:event:event-1',
        'value': '{"updated_at":"2026-11-03T10:00:00.000Z","sync_id":"local-1","deleted":false}',
        'updated_at': '2026-11-03T10:00:00.000Z',
      });
      final service = SyncApplyService(database);

      await service.apply(
        ownerUid: 'user-1',
        records: [
          remote(
            'event',
            'event-1',
            event('event-1', title: 'New title'),
            minutes: 30,
            syncId: 'remote-new',
          ),
        ],
      );

      final row = await database.findById(DatabaseConstants.events, 'event-1');
      final backups = await database.query(
        DatabaseConstants.syncMetadata,
        where: 'key LIKE ?',
        whereArgs: ['conflict:%'],
      );
      expect(row?['title'], 'New title');
      expect(backups, hasLength(1));
      expect(backups.single['value'], contains('local'));
    },
  );

  test(
    'keeps used ticket over a newer issued regression and records conflict',
    () async {
      final database = await openTestDatabase();
      await addUser(database);
      final service = SyncApplyService(database);
      await service.apply(
        ownerUid: 'user-1',
        records: [
          remote('event', 'event-1', event('event-1')),
          remote('registration', 'registration-1', {
            'event_id': 'event-1',
            'user_id': 'user-1',
            'created_at': '2026-11-01T10:00:00.000Z',
          }),
          remote(
            'ticket',
            'ticket-1',
            {
              'registration_id': 'registration-1',
              'qr_nonce': 'nonce-1',
              'issued_at': '2026-11-01T10:00:00.000Z',
              'status': 'used',
            },
            minutes: 1,
            syncId: 'used',
          ),
        ],
      );

      await service.apply(
        ownerUid: 'user-1',
        records: [
          remote(
            'ticket',
            'ticket-1',
            {
              'registration_id': 'registration-1',
              'qr_nonce': 'nonce-1',
              'issued_at': '2026-11-01T10:00:00.000Z',
              'status': 'issued',
            },
            minutes: 2,
            syncId: 'regression',
          ),
        ],
      );

      expect(
        (await database.findById(
          DatabaseConstants.tickets,
          'ticket-1',
        ))?['status'],
        'used',
      );
      final conflicts = await database.query(
        DatabaseConstants.syncMetadata,
        where: 'key LIKE ?',
        whereArgs: ['quarantine:%'],
      );
      expect(conflicts.single['value'], contains('ticket-monotonic-conflict'));
    },
  );

  test('ticket status advancement wins over an older remote timestamp', () async {
    final database = await openTestDatabase();
    await addUser(database);
    await database.insert(DatabaseConstants.events, eventValues(id: 'event-1'));
    await database.insert(DatabaseConstants.registrations, {
      'id': 'registration-1',
      'event_id': 'event-1',
      'user_id': 'user-1',
      'created_at': '2026-11-01T09:00:00.000Z',
    });
    await database.insert(DatabaseConstants.tickets, {
      'id': 'ticket-1',
      'registration_id': 'registration-1',
      'qr_nonce': 'nonce-1',
      'issued_at': '2026-11-01T09:00:00.000Z',
      'status': 'issued',
    });
    await database.insert(DatabaseConstants.syncMetadata, {
      'key': 'entity-state:ticket:ticket-1',
      'value':
          '{"updated_at":"2026-11-03T13:00:00.000Z","sync_id":"local-issued"}',
      'updated_at': '2026-11-03T13:00:00.000Z',
    });

    final result = await SyncApplyService(database).apply(
      ownerUid: 'user-1',
      records: [
        remote('ticket', 'ticket-1', {
          'registration_id': 'registration-1',
          'qr_nonce': 'nonce-1',
          'issued_at': '2026-11-01T09:00:00.000Z',
          'status': 'used',
        }),
      ],
    );

    expect(result.applied, 1);
    expect(result.backups, 1);
    expect(
      (await database.findById(
        DatabaseConstants.tickets,
        'ticket-1',
      ))?['status'],
      'used',
    );
    final state = await database.query(
      DatabaseConstants.syncMetadata,
      where: 'key = ?',
      whereArgs: ['entity-state:ticket:ticket-1'],
      limit: 1,
    );
    expect(state.single['value'], contains('2026-11-03T13:00:00.000Z'));
  });

  test(
    'attendance is append-only, idempotent, and tombstones are quarantined',
    () async {
      final database = await openTestDatabase();
      await addUser(database);
      final service = SyncApplyService(database);
      final parents = [
        remote('event', 'event-1', event('event-1')),
        remote('session', 'session-1', session('event-1')),
        remote('registration', 'registration-1', {
          'event_id': 'event-1',
          'user_id': 'user-1',
          'created_at': '2026-11-01T10:00:00.000Z',
        }),
        remote('ticket', 'ticket-1', {
          'registration_id': 'registration-1',
          'qr_nonce': 'nonce-1',
          'issued_at': '2026-11-01T10:00:00.000Z',
          'status': 'issued',
        }),
      ];
      await service.apply(
        ownerUid: 'user-1',
        records: [
          ...parents,
          remote('attendance', 'attendance-1', {
            'ticket_id': 'ticket-1',
            'session_id': 'session-1',
            'checked_in_at': '2026-12-01T10:05:00.000Z',
          }),
        ],
      );
      await service.apply(
        ownerUid: 'user-1',
        records: [
          remote(
            'attendance',
            'attendance-1',
            {
              'ticket_id': 'ticket-1',
              'session_id': 'session-1',
              'checked_in_at': '2026-12-01T11:05:00.000Z',
            },
            minutes: 1,
            syncId: 'changed',
          ),
        ],
      );
      await service.apply(
        ownerUid: 'user-1',
        records: [
          remote(
            'attendance',
            'attendance-1',
            {},
            minutes: 2,
            syncId: 'delete',
            deleted: true,
          ),
        ],
      );

      final rows = await database.query(DatabaseConstants.attendance);
      expect(rows, hasLength(1));
      expect(rows.single['checked_in_at'], '2026-12-01T10:05:00.000Z');
      expect(
        (await database.query(
          DatabaseConstants.syncMetadata,
          where: 'key LIKE ?',
          whereArgs: ['quarantine:%'],
        )).last['value'],
        contains('attendance-append-only-tombstone'),
      );
    },
  );

  test(
    'quarantines a missing parent and continues with other records',
    () async {
      final database = await openTestDatabase();
      await addUser(database);
      final service = SyncApplyService(database);

      final result = await service.apply(
        ownerUid: 'user-1',
        records: [
          remote('session', 'missing-session', session('missing-event')),
          remote('event', 'event-1', event('event-1')),
        ],
      );

      expect(result.quarantined, 1);
      expect(
        await database.findById(DatabaseConstants.events, 'event-1'),
        isNotNull,
      );
      expect(
        await database.findById(DatabaseConstants.sessions, 'missing-session'),
        isNull,
      );
      expect(
        (await database.query(
          DatabaseConstants.syncMetadata,
          where: 'key LIKE ?',
          whereArgs: ['quarantine:%'],
        )).single['value'],
        contains('missing-foreign-key-parent'),
      );
    },
  );

  test(
    'restores participant event snapshot without importing organizer UID',
    () async {
      final database = await openTestDatabase();
      await addUser(database);
      final service = SyncApplyService(database);

      final result = await service.apply(
        ownerUid: 'user-1',
        records: [
          remote('registration', 'registration-public', {
            'event_id': 'event-public',
            'user_id': 'user-1',
            'created_at': '2026-11-01T10:00:00.000Z',
            'public_event_snapshot': {
              'id': 'event-public',
              'organizer_id': 'public-organizer-redacted',
              'title': 'Public event',
              'description': 'Public description',
              'starts_at': '2026-12-01T09:00:00.000Z',
              'ends_at': '2026-12-01T17:00:00.000Z',
              'registration_closes_at': '2026-11-30T23:00:00.000Z',
              'location': 'Public hall',
              'latitude': 24.7136,
              'longitude': 46.6753,
              'organizing_entity': 'Public Foundation',
              'purpose': 'Share knowledge',
              'objectives_json': '["Build partnerships"]',
              'target_audience': 'Researchers',
              'tracks_json': '["AI"]',
              'country': 'Saudi Arabia',
              'city': 'Riyadh',
              'capacity': 10,
              'event_type': 'conference',
              'room_count': 1,
              'qr_enabled': 1,
              'public_registration_enabled': 1,
              'status': 'active',
              'created_at': '2026-11-01T09:00:00.000Z',
            },
          }),
        ],
      );

      expect(result.quarantined, 0);
      expect(
        (await database.findById(
          DatabaseConstants.events,
          'event-public',
        ))?['organizer_id'],
        'public-organizer-redacted',
      );
      final restored = await database.findById(
        DatabaseConstants.events,
        'event-public',
      );
      expect(restored?['objectives_json'], '["Build partnerships"]');
      expect(restored?['city'], 'Riyadh');
      expect(restored?['latitude'], 24.7136);
      expect(restored?['longitude'], 46.6753);
      expect(
        await database.findById(
          DatabaseConstants.users,
          'event-organizer-private-uid',
        ),
        isNull,
      );
      expect(
        await database.findById(
          DatabaseConstants.registrations,
          'registration-public',
        ),
        isNotNull,
      );
    },
  );

  test('restores public snapshots and redacted attendee stubs without private identity data', () async {
    final database = await openTestDatabase();
    await addUser(database);
    final service = SyncApplyService(database);
    final attendeePayload = {
      'ticket_id': 'anon-ticket-hash',
      'session_id': 'session-public',
      'checked_in_at': '2026-12-01T10:05:00.000Z',
      'public_event_snapshot': {
        'id': 'event-public',
        'organizer_id': 'organizer-private-uid',
        'title': 'Public event',
        'description': 'Public description',
        'starts_at': '2026-12-01T09:00:00.000Z',
        'ends_at': '2026-12-01T17:00:00.000Z',
        'location': 'Public hall',
        'capacity': 10,
        'status': 'active',
        'created_at': '2026-11-01T09:00:00.000Z',
      },
      'public_session_snapshot': {
        'id': 'session-public',
        'event_id': 'event-public',
        'title': 'Public session',
        'description': 'Public session description',
        'starts_at': '2026-12-01T10:00:00.000Z',
        'ends_at': '2026-12-01T11:00:00.000Z',
      },
      'restore_attendee_snapshot': {
        'user': {'id': 'anon-user-hash', 'name': 'مشارك مستعاد'},
        'registration': {
          'id': 'anon-registration-hash',
          'event_id': 'event-public',
          'user_id': 'anon-user-hash',
        },
        'ticket': {
          'id': 'anon-ticket-hash',
          'registration_id': 'anon-registration-hash',
          'qr_nonce': 'redacted:hash',
          'status': 'used',
        },
      },
    };

    final result = await service.apply(
      ownerUid: 'user-1',
      records: [remote('attendance', 'anon-attendance-hash', attendeePayload)],
    );

    expect(result.quarantined, 0);
    expect(
      (await database.findById(
        DatabaseConstants.events,
        'event-public',
      ))?['organizer_id'],
      'organizer-private-uid',
    );
    final organizer = await database.findById(
      DatabaseConstants.users,
      'organizer-private-uid',
    );
    expect(organizer?['name'], '');
    expect(organizer?['phone'], '');
    expect(organizer?['email'], contains('@local.invalid'));
    expect(
      (await database.findById(
        DatabaseConstants.users,
        'anon-user-hash',
      ))?['name'],
      'مشارك مستعاد',
    );
    expect(
      await database.findById(DatabaseConstants.tickets, 'anon-ticket-hash'),
      isNotNull,
    );
    expect(
      (await database.findById(
        DatabaseConstants.tickets,
        'anon-ticket-hash',
      ))?['qr_nonce'],
      startsWith('redacted:'),
    );
    expect(
      (await database.findById(
        DatabaseConstants.attendance,
        'anon-attendance-hash',
      ))?['ticket_id'],
      'anon-ticket-hash',
    );
    expect(await database.query(DatabaseConstants.syncOperations), isEmpty);
  });
}
