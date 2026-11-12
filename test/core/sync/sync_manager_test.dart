import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/core/sync/remote_sync_record.dart';
import '../../../lib/core/sync/sync_apply_service.dart';
import '../../../lib/core/sync/sync_manager.dart';
import '../../../lib/core/sync/sync_operation.dart';
import '../../../lib/core/sync/sync_queue_repository.dart';
import '../../helpers/database_test_support.dart';

final class _FakeRemote implements RemoteSyncAdapter {
  final List<SyncOperation> pushed = [];
  bool fail = false;

  @override
  Future<void> push(SyncOperation operation) async {
    if (fail) throw StateError('network unavailable');
    pushed.add(operation);
  }
}

final class _BlockingRemote implements RemoteSyncAdapter {
  final pushStarted = Completer<void>();
  final allowPushToFinish = Completer<void>();
  int pushCount = 0;

  @override
  Future<void> push(SyncOperation operation) async {
    pushCount++;
    if (!pushStarted.isCompleted) pushStarted.complete();
    await allowPushToFinish.future;
  }
}

final class _FakePagedRemote implements RemoteSyncAdapter, RemotePullAdapter {
  _FakePagedRemote(this.records);

  final List<RemoteSyncRecord> records;
  final List<String> calls = [];

  @override
  Future<void> push(SyncOperation operation) async {
    calls.add('push:${operation.entityId}');
  }

  @override
  Future<RemoteSyncPage> pullPage({
    required String ownerUid,
    String? afterDocumentId,
    int limit = 100,
  }) async {
    calls.add('pull:${afterDocumentId ?? 'start'}');
    final sorted =
        records.where((record) => record.ownerUid == ownerUid).toList()
          ..sort((a, b) => a.documentId.compareTo(b.documentId));
    final remaining = sorted
        .where(
          (record) =>
              afterDocumentId == null ||
              record.documentId.compareTo(afterDocumentId) > 0,
        )
        .toList();
    final page = remaining.take(limit).toList();
    final hasMore = remaining.length > page.length;
    return RemoteSyncPage(
      records: page,
      cursor: page.isEmpty ? afterDocumentId : page.last.documentId,
      hasMore: hasMore,
    );
  }
}

void main() {
  test('يرفع العمليات المملوكة للمستخدم الحالي فقط', () async {
    final database = await openTestDatabase();
    final queue = SyncQueueRepository(database);
    await queue.enqueue(
      ownerUid: 'firebase-a',
      entityType: 'saved_session',
      entityId: 'saved-a',
      operation: SyncOperationType.create,
      payload: {'user_id': 'firebase-a', 'id': 'saved-a'},
    );
    await queue.enqueue(
      ownerUid: 'firebase-b',
      entityType: 'saved_session',
      entityId: 'saved-b',
      operation: SyncOperationType.create,
      payload: {'user_id': 'firebase-b', 'id': 'saved-b'},
    );
    final remote = _FakeRemote();
    final manager = SyncManager(queue, remote: remote);

    final snapshot = await manager.synchronize(ownerUid: 'firebase-a');

    expect(snapshot.availability, SyncAvailability.ready);
    expect(snapshot.pendingCount, 0);
    expect(remote.pushed.map((operation) => operation.entityId), ['saved-a']);
    expect(await queue.pendingCount(ownerUid: 'firebase-b'), 1);
  });

  test('يعيد الفشل إلى outbox ويستطيع المحاولة لاحقاً', () async {
    final database = await openTestDatabase();
    final queue = SyncQueueRepository(database);
    await queue.enqueue(
      ownerUid: 'firebase-a',
      entityType: 'event',
      entityId: 'event-a',
      operation: SyncOperationType.create,
      payload: {'organizer_id': 'firebase-a', 'id': 'event-a'},
    );
    final remote = _FakeRemote()..fail = true;
    final manager = SyncManager(queue, remote: remote);

    final failed = await manager.synchronize(ownerUid: 'firebase-a');
    expect(failed.availability, SyncAvailability.failed);
    expect(failed.pendingCount, 1);
    expect(failed.lastError, contains('network unavailable'));
    expect((await queue.pending(ownerUid: 'firebase-a')).single.attempts, 1);

    remote.fail = false;
    final retried = await manager.synchronize(ownerUid: 'firebase-a');
    expect(retried.availability, SyncAvailability.ready);
    expect(retried.pendingCount, 0);
    expect(remote.pushed.single.entityId, 'event-a');
  });

  test('يرفض جلسة زائر قبل الاتصال بالخدمة البعيدة', () async {
    final database = await openTestDatabase();
    final remote = _FakeRemote();
    final manager = SyncManager(SyncQueueRepository(database), remote: remote);

    await expectLater(
      manager.synchronize(ownerUid: 'guest-local'),
      throwsStateError,
    );
    expect(remote.pushed, isEmpty);
  });

  test('يستعيد كل صفحات UID قبل رفع outbox ويبلغ عن النتائج', () async {
    final database = await openTestDatabase();
    await database.insert(
      DatabaseConstants.users,
      userValues(id: 'firebase-a', role: 'organizer'),
    );
    final now = DateTime.utc(2026, 11, 3, 12);
    RemoteSyncRecord record(String id) => RemoteSyncRecord(
      documentId: 'doc-$id',
      ownerUid: 'firebase-a',
      entityType: 'event',
      entityId: id,
      payload: {
        ...eventValues(id: id, organizerId: 'firebase-a'),
        'owner_uid': 'firebase-a',
      },
      deleted: false,
      updatedAt: now,
      createdAt: now,
      syncId: 'remote-$id',
    );
    final remote = _FakePagedRemote([record('event-a'), record('event-b')]);
    final queue = SyncQueueRepository(database);
    await queue.enqueue(
      ownerUid: 'firebase-a',
      entityType: 'contact',
      entityId: 'contact-a',
      operation: SyncOperationType.create,
      payload: {'id': 'contact-a', 'owner_id': 'firebase-a', 'name': 'Contact'},
    );
    final manager = SyncManager(
      queue,
      remote: remote,
      restoreService: SyncApplyService(database),
      pageSize: 1,
    );

    final result = await manager.synchronize(ownerUid: 'firebase-a');

    expect(result.availability, SyncAvailability.ready);
    expect(result.restoredCount, 2);
    expect(result.pendingCount, 0);
    expect(
      await database.findById(DatabaseConstants.events, 'event-a'),
      isNotNull,
    );
    expect(
      await database.findById(DatabaseConstants.events, 'event-b'),
      isNotNull,
    );
    expect(
      remote.calls.take(2).every((call) => call.startsWith('pull:')),
      isTrue,
    );
    expect(remote.calls.last, 'push:contact-a');
  });

  test('يجمع طلبات المزامنة المتزامنة للحساب نفسه في عملية واحدة', () async {
    final database = await openTestDatabase();
    final queue = SyncQueueRepository(database);
    await queue.enqueue(
      ownerUid: 'firebase-a',
      entityType: 'event',
      entityId: 'event-a',
      operation: SyncOperationType.create,
      payload: {'id': 'event-a', 'organizer_id': 'firebase-a'},
    );
    final remote = _BlockingRemote();
    final manager = SyncManager(queue, remote: remote);

    final first = manager.synchronize(ownerUid: 'firebase-a');
    await remote.pushStarted.future;
    final second = manager.synchronize(ownerUid: 'firebase-a');

    expect(identical(first, second), isTrue);
    remote.allowPushToFinish.complete();
    final results = await Future.wait([first, second]);

    expect(remote.pushCount, 1);
    expect(results.every((result) => result.pendingCount == 0), isTrue);
  });
}
