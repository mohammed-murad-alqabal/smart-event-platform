import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../database/database_constants.dart';
import '../database/local_database.dart';
import 'sync_operation.dart';

final class SyncQueueRepository {
  const SyncQueueRepository(this.database);
  final LocalDatabase database;

  Future<void> enqueue({required String entityType, required String entityId, required SyncOperationType operation, required Map<String, Object?> payload}) async {
    final now = DateTime.now().toUtc();
    final item = SyncOperation(id: 'sync-${now.microsecondsSinceEpoch}', entityType: entityType, entityId: entityId, operation: operation, payloadJson: jsonEncode(payload), status: SyncOperationStatus.pending, attempts: 0, createdAt: now, updatedAt: now);
    await database.insert(DatabaseConstants.syncOperations, item.toMap());
  }

  Future<List<SyncOperation>> pending({int limit = 50}) async {
    final rows = await database.query(DatabaseConstants.syncOperations, where: 'status IN (?, ?, ?)', whereArgs: [SyncOperationStatus.pending.name, SyncOperationStatus.failed.name, SyncOperationStatus.inFlight.storageName], orderBy: 'created_at ASC', limit: limit);
    return rows.map(SyncOperation.fromMap).toList();
  }

  Future<int> pendingCount() async {
    final rows = await database.query(DatabaseConstants.syncOperations, columns: ['COUNT(*) AS count'], where: 'status IN (?, ?, ?)', whereArgs: [SyncOperationStatus.pending.name, SyncOperationStatus.failed.name, SyncOperationStatus.inFlight.storageName]);
    return rows.isEmpty ? 0 : rows.first['count']! as int;
  }

  Future<void> markInFlight(String id, int attempts) async => database.update(DatabaseConstants.syncOperations, {'status': SyncOperationStatus.inFlight.storageName, 'attempts': attempts, 'updated_at': DateTime.now().toUtc().toIso8601String()}, where: 'id = ?', whereArgs: [id]);
  Future<void> markFailed(String id, String message) async => database.update(DatabaseConstants.syncOperations, {'status': SyncOperationStatus.failed.name, 'last_error': message, 'updated_at': DateTime.now().toUtc().toIso8601String()}, where: 'id = ?', whereArgs: [id]);
  Future<void> markCompleted(String id) async => database.update(DatabaseConstants.syncOperations, {'status': SyncOperationStatus.completed.name, 'last_error': null, 'updated_at': DateTime.now().toUtc().toIso8601String()}, where: 'id = ?', whereArgs: [id]);
}
