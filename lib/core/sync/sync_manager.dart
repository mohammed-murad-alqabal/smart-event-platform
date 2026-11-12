import 'remote_sync_record.dart';
import 'sync_apply_service.dart';
import 'sync_operation.dart';
import 'sync_queue_repository.dart';

enum SyncAvailability { localOnly, ready, syncing, failed }

final class SyncSnapshot {
  const SyncSnapshot({
    required this.availability,
    required this.pendingCount,
    this.lastError,
    this.lastAttemptAt,
    this.restoredCount = 0,
    this.conflictCount = 0,
    this.quarantinedCount = 0,
  });

  final SyncAvailability availability;
  final int pendingCount;
  final String? lastError;
  final DateTime? lastAttemptAt;
  final int restoredCount;
  final int conflictCount;
  final int quarantinedCount;
}

abstract interface class RemoteSyncAdapter {
  Future<void> push(SyncOperation operation);
}

final class DisabledRemoteSyncAdapter implements RemoteSyncAdapter {
  const DisabledRemoteSyncAdapter();

  @override
  Future<void> push(SyncOperation operation) =>
      throw const SyncUnavailableException();
}

class SyncUnavailableException implements Exception {
  const SyncUnavailableException();

  @override
  String toString() => 'المزامنة البعيدة غير مفعلة في الإصدار المحلي.';
}

final class SyncManager {
  SyncManager(
    this.queue, {
    this.remote = const DisabledRemoteSyncAdapter(),
    this.restoreService,
    this.pageSize = 100,
    this.maxRemoteRecords = 20000,
  }) : assert(pageSize > 0),
       assert(maxRemoteRecords > 0);

  final SyncQueueRepository queue;
  final RemoteSyncAdapter remote;
  final SyncApplyService? restoreService;
  final int pageSize;
  final int maxRemoteRecords;

  Future<SyncSnapshot>? _activeSync;
  String? _activeOwnerUid;

  bool get isRemoteEnabled => remote is! DisabledRemoteSyncAdapter;
  bool get isBidirectionalEnabled =>
      remote is RemotePullAdapter && restoreService != null;

  Future<SyncSnapshot> snapshot({String? ownerUid}) async => SyncSnapshot(
    availability: isRemoteEnabled
        ? SyncAvailability.ready
        : SyncAvailability.localOnly,
    pendingCount: await queue.pendingCount(ownerUid: ownerUid),
  );

  /// Restores the full owner-scoped remote snapshot, then pushes local outbox.
  ///
  /// Each run intentionally starts the paginated download at the beginning
  /// instead of persisting a document-id cursor. A full rescan is idempotent and
  /// cannot miss an existing document whose earlier ID is updated later. It is
  /// appropriate for the current bounded offline-first dataset; a future large
  /// dataset should introduce a server change-log rather than a fragile cursor.
  Future<SyncSnapshot> synchronize({required String ownerUid}) {
    if (ownerUid.trim().isEmpty || ownerUid.startsWith('guest-')) {
      return Future<SyncSnapshot>.error(
        StateError('تحتاج إلى حساب Firebase مسجل لتفعيل المزامنة السحابية.'),
      );
    }

    final active = _activeSync;
    if (active != null) {
      if (_activeOwnerUid != ownerUid) {
        return Future<SyncSnapshot>.error(
          StateError('هناك مزامنة نشطة لنطاق حساب آخر.'),
        );
      }
      return active;
    }

    late final Future<SyncSnapshot> tracked;
    tracked = _synchronize(ownerUid: ownerUid).whenComplete(() {
      if (identical(_activeSync, tracked)) {
        _activeSync = null;
        _activeOwnerUid = null;
      }
    });
    _activeOwnerUid = ownerUid;
    _activeSync = tracked;
    return tracked;
  }

  Future<SyncSnapshot> _synchronize({required String ownerUid}) async {
    final attemptedAt = DateTime.now().toUtc();
    var restoredCount = 0;
    var conflictCount = 0;
    var quarantinedCount = 0;

    if (remote is RemotePullAdapter) {
      final applier = restoreService;
      if (applier == null) {
        throw StateError('خدمة الاستعادة المحلية غير مهيأة.');
      }
      final records = await _downloadAll(remote as RemotePullAdapter, ownerUid);
      if (records.isNotEmpty) {
        final result = await applier.apply(
          ownerUid: ownerUid,
          records: records,
        );
        restoredCount = result.applied;
        conflictCount = result.backups;
        quarantinedCount = result.quarantined;
      }
    }

    final items = await queue.pending(ownerUid: ownerUid);
    if (!isRemoteEnabled && items.isEmpty) {
      return SyncSnapshot(
        availability: SyncAvailability.localOnly,
        pendingCount: 0,
        lastAttemptAt: attemptedAt,
        restoredCount: restoredCount,
        conflictCount: conflictCount,
        quarantinedCount: quarantinedCount,
      );
    }
    var failed = false;
    String? error;
    for (final item in items) {
      await queue.markInFlight(item.id, item.attempts + 1);
      try {
        await remote.push(item);
        await queue.markCompleted(item.id);
      } on SyncUnavailableException catch (exception) {
        await queue.markFailed(item.id, exception.toString());
        failed = true;
        error = exception.toString();
        break;
      } catch (exception) {
        await queue.markFailed(item.id, exception.toString());
        failed = true;
        error = exception.toString();
      }
    }
    return SyncSnapshot(
      availability: failed ? SyncAvailability.failed : SyncAvailability.ready,
      pendingCount: await queue.pendingCount(ownerUid: ownerUid),
      lastError: error,
      lastAttemptAt: attemptedAt,
      restoredCount: restoredCount,
      conflictCount: conflictCount,
      quarantinedCount: quarantinedCount,
    );
  }

  Future<List<RemoteSyncRecord>> _downloadAll(
    RemotePullAdapter adapter,
    String ownerUid,
  ) async {
    final records = <RemoteSyncRecord>[];
    String? cursor;
    var pageCount = 0;
    while (true) {
      if (++pageCount > (maxRemoteRecords ~/ pageSize) + 1) {
        throw StateError('تجاوز استرجاع السحابة حد الصفحات المسموح.');
      }
      final page = await adapter.pullPage(
        ownerUid: ownerUid,
        afterDocumentId: cursor,
        limit: pageSize,
      );
      for (final record in page.records) {
        if (record.ownerUid != ownerUid) {
          throw StateError('رفضت الاستعادة سجلًا لا يخص الحساب الحالي.');
        }
      }
      records.addAll(page.records);
      if (records.length > maxRemoteRecords) {
        throw StateError('تجاوزت بيانات الاستعادة الحد الآمن لكل تشغيل.');
      }
      if (!page.hasMore) break;
      if (page.records.isEmpty ||
          page.cursor == null ||
          page.cursor == cursor) {
        throw StateError('تعذر متابعة صفحات استعادة Firestore بأمان.');
      }
      cursor = page.cursor;
    }
    return records;
  }
}
