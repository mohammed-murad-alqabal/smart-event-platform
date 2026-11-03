import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/sync/firestore_sync_adapter.dart';
import '../../../lib/core/sync/sync_operation.dart';

void main() {
  group('FirestoreRemoteSyncAdapter', () {
    late FakeSyncStore store;
    late FirestoreRemoteSyncAdapter adapter;

    setUp(() {
      store = FakeSyncStore();
      adapter = FirestoreRemoteSyncAdapter.forTesting(
        store: store,
        ownerResolver: () => 'user-1',
      );
    });

    test('يرفض owner mismatch', () async {
      final operation = operationFor(
        entityType: 'event',
        entityId: 'event-1',
        payload: {
          'owner_uid': 'another-user',
          'updatedAt': '2026-01-01T00:00:00Z',
        },
      );

      expect(
        () => adapter.push(operation),
        throwsA(isA<SyncOwnershipException>()),
      );
      expect(store.writes, isEmpty);
    });

    test('يرفض guest/no auth', () async {
      final guestAdapter = FirestoreRemoteSyncAdapter.forTesting(
        store: store,
        ownerResolver: () => null,
      );

      expect(
        () => guestAdapter.push(operationFor(payload: {'owner_uid': 'user-1'})),
        throwsA(isA<SyncAuthenticationException>()),
      );
      expect(store.writes, isEmpty);
    });

    test('يرفض unknown entity', () async {
      expect(
        () => adapter.push(
          operationFor(
            entityType: 'admin_secret',
            payload: {'owner_uid': 'user-1'},
          ),
        ),
        throwsA(isA<SyncUnknownEntityException>()),
      );
      expect(store.writes, isEmpty);
    });

    test('يكتب بالسجل المحدد ويكون التكرار idempotent', () async {
      final operation = operationFor(
        entityType: 'ticket',
        entityId: 'ticket/1',
        payload: {
          'owner_uid': 'user-1',
          'updatedAt': '2026-01-01T00:00:00Z',
          'status': 'issued',
        },
      );

      await adapter.push(operation);
      await adapter.push(operation);

      expect(store.writes, hasLength(2));
      expect(store.documents, hasLength(1));
      final path = store.writes.first;
      expect(
        path,
        FirestoreRemoteSyncAdapter.documentPathFor(
          uid: 'user-1',
          entityType: 'ticket',
          entityId: 'ticket/1',
        ),
      );
      expect(store.documents[path]!['deleted'], false);
      expect(store.documents[path]!['entityType'], 'ticket');
    });

    test('يكتب delete كتومبستون ولا ينفذ hard delete', () async {
      final operation = operationFor(
        entityType: 'saved_session',
        entityId: 'saved-1',
        type: SyncOperationType.delete,
        payload: {'user_id': 'user-1'},
      );

      await adapter.push(operation);

      final record = store.documents.values.single;
      expect(record['deleted'], true);
      expect(store.deletes, isEmpty);
    });

    test('يتجاهل تحديثاً أقدم وفق last-write-wins', () async {
      final newer = operationFor(
        entityId: 'session-1',
        payload: {
          'owner_uid': 'user-1',
          'updatedAt': '2026-01-02T00:00:00Z',
          'title': 'new',
        },
      );
      final older = operationFor(
        entityId: 'session-1',
        id: 'older',
        payload: {
          'owner_uid': 'user-1',
          'updatedAt': '2026-01-01T00:00:00Z',
          'title': 'old',
        },
      );

      await adapter.push(newer);
      await adapter.push(older);

      expect(store.writes, hasLength(1));
      expect(
        store.documents.values.single['payload'],
        containsPair('title', 'new'),
      );
    });

    test(
      'does not push an issued ticket over a remotely used ticket',
      () async {
        final path = FirestoreRemoteSyncAdapter.documentPathFor(
          uid: 'user-1',
          entityType: 'ticket',
          entityId: 'ticket-1',
        );
        store.documents[path] = {
          'owner_uid': 'user-1',
          'entityType': 'ticket',
          'entityId': 'ticket-1',
          'payload': {
            'id': 'ticket-1',
            'owner_uid': 'user-1',
            'status': 'used',
          },
          'payloadJson':
              '{"id":"ticket-1","owner_uid":"user-1","status":"used"}',
          'deleted': false,
          'updatedAt': DateTime.utc(2026, 1, 2),
          'createdAt': DateTime.utc(2026, 1, 1),
          'syncId': 'remote-used',
        };

        await adapter.push(
          operationFor(
            entityType: 'ticket',
            entityId: 'ticket-1',
            payload: {
              'owner_uid': 'user-1',
              'status': 'issued',
              'updatedAt': '2027-01-01T00:00:00.000Z',
            },
          ),
        );

        expect(store.writes, isEmpty);
        expect(
          store.documents[path]!['payload'],
          containsPair('status', 'used'),
        );
      },
    );

    test(
      'pushes a stronger ticket status even when its device clock is older',
      () async {
        final path = FirestoreRemoteSyncAdapter.documentPathFor(
          uid: 'user-1',
          entityType: 'ticket',
          entityId: 'ticket-1',
        );
        store.documents[path] = {
          'owner_uid': 'user-1',
          'entityType': 'ticket',
          'entityId': 'ticket-1',
          'payload': {
            'id': 'ticket-1',
            'owner_uid': 'user-1',
            'status': 'issued',
          },
          'payloadJson':
              '{"id":"ticket-1","owner_uid":"user-1","status":"issued"}',
          'deleted': false,
          'updatedAt': DateTime.utc(2026, 1, 2),
          'createdAt': DateTime.utc(2026, 1, 1),
          'syncId': 'remote-issued',
        };

        await adapter.push(
          operationFor(
            entityType: 'ticket',
            entityId: 'ticket-1',
            payload: {
              'owner_uid': 'user-1',
              'status': 'used',
              'updatedAt': '2026-01-01T00:00:00.000Z',
            },
          ),
        );

        expect(store.writes, hasLength(1));
        final saved = store.documents[path]!;
        expect(saved['payload'], containsPair('status', 'used'));
        expect(
          (saved['updatedAt'] as DateTime).isAfter(DateTime.utc(2026, 1, 2)),
          isTrue,
        );
      },
    );

    test('يسحب صفحات خاصة بالمالك ويكمل من cursor المستند', () async {
      for (final entityId in ['session-a', 'session-b']) {
        final path = FirestoreRemoteSyncAdapter.documentPathFor(
          uid: 'user-1',
          entityType: 'session',
          entityId: entityId,
        );
        store.documents[path] = {
          'owner_uid': 'user-1',
          'entityType': 'session',
          'entityId': entityId,
          'payload': {'id': entityId, 'owner_uid': 'user-1'},
          'payloadJson': '{"id":"$entityId","owner_uid":"user-1"}',
          'deleted': false,
          'updatedAt': DateTime.utc(2026, 1, 1),
          'createdAt': DateTime.utc(2026, 1, 1),
          'syncId': 'sync-$entityId',
        };
      }
      final otherPath = FirestoreRemoteSyncAdapter.documentPathFor(
        uid: 'user-2',
        entityType: 'session',
        entityId: 'private-session',
      );
      store.documents[otherPath] = {
        'owner_uid': 'user-2',
        'entityType': 'session',
        'entityId': 'private-session',
        'payload': {'id': 'private-session', 'owner_uid': 'user-2'},
        'payloadJson': '{"id":"private-session","owner_uid":"user-2"}',
        'deleted': false,
        'updatedAt': DateTime.utc(2026, 1, 1),
        'createdAt': DateTime.utc(2026, 1, 1),
        'syncId': 'sync-private',
      };

      final first = await adapter.pullPage(ownerUid: 'user-1', limit: 1);
      expect(first.records, hasLength(1));
      expect(first.records.single.ownerUid, 'user-1');
      expect(first.hasMore, isTrue);

      final second = await adapter.pullPage(
        ownerUid: 'user-1',
        afterDocumentId: first.cursor,
        limit: 1,
      );
      expect(second.records, hasLength(1));
      expect(
        second.records.single.entityId,
        isNot(first.records.single.entityId),
      );
      expect(second.records.single.ownerUid, 'user-1');
      expect(second.hasMore, isTrue);
    });

    test('يرفض سجل pull بحمولة مملوكة لحساب آخر', () async {
      final path = FirestoreRemoteSyncAdapter.documentPathFor(
        uid: 'user-1',
        entityType: 'session',
        entityId: 'session-1',
      );
      store.documents[path] = {
        'owner_uid': 'user-1',
        'entityType': 'session',
        'entityId': 'session-1',
        'payload': {'id': 'session-1', 'owner_uid': 'user-2'},
        'payloadJson': '{"id":"session-1","owner_uid":"user-2"}',
        'deleted': false,
        'updatedAt': DateTime.utc(2026, 1, 1),
        'createdAt': DateTime.utc(2026, 1, 1),
        'syncId': 'sync-session-1',
      };

      await expectLater(
        adapter.pullPage(ownerUid: 'user-1'),
        throwsA(isA<SyncOwnershipException>()),
      );
    });
  });
}

SyncOperation operationFor({
  String id = 'sync-1',
  String entityType = 'session',
  String entityId = 'entity-1',
  SyncOperationType type = SyncOperationType.update,
  Map<String, Object?> payload = const {'owner_uid': 'user-1'},
}) {
  final now = DateTime.utc(2026, 1, 1);
  return SyncOperation(
    id: id,
    entityType: entityType,
    entityId: entityId,
    operation: type,
    payloadJson: jsonEncode({'id': entityId, ...payload}),
    status: SyncOperationStatus.pending,
    attempts: 0,
    createdAt: now,
    updatedAt: now,
  );
}

final class FakeSyncStore implements FirestoreSyncStore {
  final Map<String, Map<String, Object?>> documents = {};
  final List<String> writes = [];
  final List<String> deletes = [];

  @override
  Future<Map<String, Object?>?> read(String path) async => documents[path];

  @override
  Future<void> set(String path, Map<String, Object?> data) async {
    writes.add(path);
    documents[path] = Map<String, Object?>.from(data);
  }

  @override
  Future<List<Map<String, Object?>>> listPage(
    String uid, {
    String? afterDocumentId,
    required int limit,
  }) async {
    final prefix = 'users/$uid/sync_records/';
    final entries =
        documents.entries
            .where(
              (entry) =>
                  entry.key.startsWith(prefix) &&
                  entry.value['owner_uid'] == uid,
            )
            .toList()
          ..sort((a, b) => a.key.compareTo(b.key));
    final after = afterDocumentId;
    final page = entries
        .where((entry) {
          final id = entry.key.substring(prefix.length);
          return after == null || id.compareTo(after) > 0;
        })
        .take(limit);
    return page
        .map(
          (entry) => <String, Object?>{
            'document_id': entry.key.substring(prefix.length),
            ...entry.value,
          },
        )
        .toList(growable: false);
  }
}
