import 'dart:async';
import 'dart:math';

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
    this.leaseDuration = SyncQueueRepository.syncLeaseDuration,
    this.leaseRefreshInterval = const Duration(minutes: 5),
  }) : assert(pageSize > 0),
       assert(maxRemoteRecords > 0),
       assert(leaseDuration > Duration.zero),
       assert(leaseRefreshInterval > Duration.zero),
       assert(leaseRefreshInterval < leaseDuration);

  static final Random _leaseTokenRandom = Random.secure();

  final SyncQueueRepository queue;
  final RemoteSyncAdapter remote;
  final SyncApplyService? restoreService;
  final int pageSize;
  final int maxRemoteRecords;
  final Duration leaseDuration;
  final Duration leaseRefreshInterval;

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
  /// A durable SQLite lease serializes independent foreground/background
  /// managers for the same UID; [shouldContinue] is rechecked between requests.
  /// A periodic heartbeat refreshes the lease while a remote request is pending.
  Future<SyncSnapshot> synchronize({
    required String ownerUid,
    Future<bool> Function()? shouldContinue,
  }) {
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

    final continueCheck = shouldContinue ?? () async => true;
    late final Future<SyncSnapshot> tracked;
    tracked =
        _synchronizeWithLease(
          ownerUid: ownerUid,
          shouldContinue: continueCheck,
        ).whenComplete(() {
          if (identical(_activeSync, tracked)) {
            _activeSync = null;
            _activeOwnerUid = null;
          }
        });
    _activeOwnerUid = ownerUid;
    _activeSync = tracked;
    return tracked;
  }

  Future<SyncSnapshot> _synchronizeWithLease({
    required String ownerUid,
    required Future<bool> Function() shouldContinue,
  }) async {
    final attemptedAt = DateTime.now().toUtc();
    if (!await shouldContinue()) {
      return _snapshotAfterStop(ownerUid: ownerUid, attemptedAt: attemptedAt);
    }

    final leaseToken =
        '${attemptedAt.microsecondsSinceEpoch}-${identityHashCode(this)}-'
        '${_leaseTokenRandom.nextInt(1 << 31)}';
    final acquired = await queue.tryAcquireSyncLease(
      ownerUid: ownerUid,
      leaseToken: leaseToken,
      duration: leaseDuration,
    );
    if (!acquired) {
      return SyncSnapshot(
        availability: SyncAvailability.syncing,
        pendingCount: await queue.pendingCount(ownerUid: ownerUid),
        lastAttemptAt: attemptedAt,
      );
    }

    var leaseLost = false;
    Future<bool>? renewalInProgress;
    Future<bool> renewLease() {
      final activeRenewal = renewalInProgress;
      if (activeRenewal != null) return activeRenewal;

      late final Future<bool> renewal;
      renewal = queue
          .renewSyncLease(
            ownerUid: ownerUid,
            leaseToken: leaseToken,
            duration: leaseDuration,
          )
          .whenComplete(() {
            if (identical(renewalInProgress, renewal)) {
              renewalInProgress = null;
            }
          });
      renewalInProgress = renewal;
      return renewal;
    }

    Future<bool> ensureLease() async {
      if (leaseLost) return false;
      try {
        final renewed = await renewLease();
        if (!renewed) leaseLost = true;
        return renewed;
      } on Object {
        leaseLost = true;
        return false;
      }
    }

    Future<bool> mayContinue() async {
      if (!await shouldContinue()) return false;
      return ensureLease();
    }

    final heartbeat = Timer.periodic(leaseRefreshInterval, (_) {
      if (leaseLost) return;
      unawaited(() async {
        try {
          if (!await renewLease()) leaseLost = true;
        } on Object {
          leaseLost = true;
        }
      }());
    });

    late final SyncSnapshot snapshot;
    try {
      snapshot = await _synchronize(
        ownerUid: ownerUid,
        leaseToken: leaseToken,
        shouldContinue: mayContinue,
        renewLease: ensureLease,
      );
    } finally {
      heartbeat.cancel();
      final activeRenewal = renewalInProgress;
      if (activeRenewal != null) {
        try {
          await activeRenewal;
        } on Object {
          // Release below remains token-protected if renewal failed.
        }
      }
      await queue.releaseSyncLease(ownerUid: ownerUid, leaseToken: leaseToken);
    }
    if (!leaseLost) return snapshot;
    return SyncSnapshot(
      availability: SyncAvailability.failed,
      pendingCount: await queue.pendingCount(ownerUid: ownerUid),
      lastError: 'فُقد lease المحلي قبل اكتمال المزامنة.',
      lastAttemptAt: snapshot.lastAttemptAt,
      restoredCount: snapshot.restoredCount,
      conflictCount: snapshot.conflictCount,
      quarantinedCount: snapshot.quarantinedCount,
    );
  }

  Future<SyncSnapshot> _synchronize({
    required String ownerUid,
    required String leaseToken,
    required Future<bool> Function() shouldContinue,
    required Future<bool> Function() renewLease,
  }) async {
    final attemptedAt = DateTime.now().toUtc();
    var restoredCount = 0;
    var conflictCount = 0;
    var quarantinedCount = 0;

    if (!await shouldContinue()) {
      return _snapshotAfterStop(ownerUid: ownerUid, attemptedAt: attemptedAt);
    }

    if (remote is RemotePullAdapter) {
      final applier = restoreService;
      if (applier == null) {
        throw StateError('خدمة الاستعادة المحلية غير مهيأة.');
      }
      final records = await _downloadAll(
        remote as RemotePullAdapter,
        ownerUid,
        shouldContinue: shouldContinue,
      );
      if (records == null || !await shouldContinue()) {
        return _snapshotAfterStop(ownerUid: ownerUid, attemptedAt: attemptedAt);
      }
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

    if (!await shouldContinue()) {
      return _snapshotAfterStop(
        ownerUid: ownerUid,
        attemptedAt: attemptedAt,
        restoredCount: restoredCount,
        conflictCount: conflictCount,
        quarantinedCount: quarantinedCount,
      );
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
      if (!await shouldContinue()) break;
      await queue.markInFlight(item.id, item.attempts + 1);
      if (!await shouldContinue()) {
        await queue.releaseUnsent(
          item.id,
          attempts: item.attempts,
          ownerUid: ownerUid,
          leaseToken: leaseToken,
        );
        break;
      }
      try {
        await remote.push(item);
        if (!await renewLease()) break;
        await queue.markCompleted(item.id);
      } on SyncUnavailableException catch (exception) {
        if (!await shouldContinue()) break;
        await queue.markFailed(item.id, exception.toString());
        failed = true;
        error = exception.toString();
        break;
      } catch (exception) {
        if (!await shouldContinue()) break;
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

  Future<SyncSnapshot> _snapshotAfterStop({
    required String ownerUid,
    required DateTime attemptedAt,
    int restoredCount = 0,
    int conflictCount = 0,
    int quarantinedCount = 0,
  }) async => SyncSnapshot(
    availability: SyncAvailability.ready,
    pendingCount: await queue.pendingCount(ownerUid: ownerUid),
    lastAttemptAt: attemptedAt,
    restoredCount: restoredCount,
    conflictCount: conflictCount,
    quarantinedCount: quarantinedCount,
  );

  Future<List<RemoteSyncRecord>?> _downloadAll(
    RemotePullAdapter adapter,
    String ownerUid, {
    required Future<bool> Function() shouldContinue,
  }) async {
    final records = <RemoteSyncRecord>[];
    String? cursor;
    var pageCount = 0;
    while (true) {
      if (!await shouldContinue()) return null;
      if (++pageCount > (maxRemoteRecords ~/ pageSize) + 1) {
        throw StateError('تجاوز استرجاع السحابة حد الصفحات المسموح.');
      }
      final page = await adapter.pullPage(
        ownerUid: ownerUid,
        afterDocumentId: cursor,
        limit: pageSize,
      );
      if (!await shouldContinue()) return null;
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
