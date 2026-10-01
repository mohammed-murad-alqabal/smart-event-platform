import 'sync_operation.dart';
import 'sync_queue_repository.dart';

enum SyncAvailability { localOnly, ready, syncing, failed }

final class SyncSnapshot {
  const SyncSnapshot({required this.availability, required this.pendingCount, this.lastError, this.lastAttemptAt});
  final SyncAvailability availability;
  final int pendingCount;
  final String? lastError;
  final DateTime? lastAttemptAt;
}

abstract interface class RemoteSyncAdapter {
  Future<void> push(SyncOperation operation);
}

final class DisabledRemoteSyncAdapter implements RemoteSyncAdapter {
  const DisabledRemoteSyncAdapter();
  @override
  Future<void> push(SyncOperation operation) => throw const SyncUnavailableException();
}

class SyncUnavailableException implements Exception {
  const SyncUnavailableException();
  @override
  String toString() => 'المزامنة البعيدة غير مفعلة في الإصدار المحلي.';
}

final class SyncManager {
  const SyncManager(this.queue, {this.remote = const DisabledRemoteSyncAdapter()});
  final SyncQueueRepository queue;
  final RemoteSyncAdapter remote;

  Future<SyncSnapshot> snapshot() async => SyncSnapshot(availability: SyncAvailability.localOnly, pendingCount: await queue.pendingCount());

  Future<SyncSnapshot> synchronize() async {
    final items = await queue.pending();
    if (items.isEmpty) return SyncSnapshot(availability: SyncAvailability.localOnly, pendingCount: 0, lastAttemptAt: DateTime.now().toUtc());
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
    return SyncSnapshot(availability: failed ? SyncAvailability.failed : SyncAvailability.localOnly, pendingCount: await queue.pendingCount(), lastError: error, lastAttemptAt: DateTime.now().toUtc());
  }
}
