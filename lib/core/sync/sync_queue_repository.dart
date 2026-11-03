import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../database/database_constants.dart';
import '../database/local_database.dart';
import 'sync_operation.dart';

final class SyncQueueRepository {
  const SyncQueueRepository(this.database);

  static int _sequence = 0;

  final LocalDatabase database;

  Future<void> enqueue({
    required String ownerUid,
    required String entityType,
    required String entityId,
    required SyncOperationType operation,
    required Map<String, Object?> payload,
  }) => database.transaction(
    (tx) => enqueueInTransaction(
      tx,
      ownerUid: ownerUid,
      entityType: entityType,
      entityId: entityId,
      operation: operation,
      payload: payload,
    ),
  );

  Future<void> enqueueInTransaction(
    Transaction transaction, {
    required String ownerUid,
    required String entityType,
    required String entityId,
    required SyncOperationType operation,
    required Map<String, Object?> payload,
  }) async {
    if (ownerUid.trim().isEmpty) {
      throw ArgumentError.value(
        ownerUid,
        'ownerUid',
        'يجب تحديد مالك العملية.',
      );
    }
    final payloadId = payload['id'];
    if (payloadId != null && payloadId != entityId) {
      throw ArgumentError.value(
        payloadId,
        'payload.id',
        'يجب أن يطابق معرّف عملية المزامنة.',
      );
    }
    final now = DateTime.now().toUtc();
    final enrichedPayload = <String, Object?>{
      ...payload,
      'id': entityId,
      'owner_uid': ownerUid,
    };
    final item = SyncOperation(
      id: 'sync-${now.microsecondsSinceEpoch}-${_sequence++}',
      entityType: entityType,
      entityId: entityId,
      operation: operation,
      payloadJson: jsonEncode(enrichedPayload),
      status: SyncOperationStatus.pending,
      attempts: 0,
      createdAt: now,
      updatedAt: now,
    );
    await transaction.insert(DatabaseConstants.syncOperations, item.toMap());
    await transaction.insert(DatabaseConstants.syncMetadata, {
      'key': 'entity-state:$entityType:$entityId',
      'value': jsonEncode({
        'updated_at': now.toIso8601String(),
        'sync_id': item.id,
        'operation': operation.name,
        'deleted': operation == SyncOperationType.delete,
        'payload': enrichedPayload,
      }),
      'updated_at': now.toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<SyncOperation>> pending({
    int limit = 50,
    String? ownerUid,
  }) async {
    final result = <SyncOperation>[];
    var offset = 0;
    while (true) {
      final rows = await database.query(
        DatabaseConstants.syncOperations,
        where: 'status IN (?, ?, ?)',
        whereArgs: [
          SyncOperationStatus.pending.name,
          SyncOperationStatus.failed.name,
          SyncOperationStatus.inFlight.storageName,
        ],
        orderBy: 'created_at ASC',
        limit: limit,
        offset: offset,
      );
      if (rows.isEmpty) break;
      result.addAll(rows.map(SyncOperation.fromMap));
      if (rows.length < limit) break;
      offset += limit;
    }
    if (ownerUid == null) return result;

    final owned = <SyncOperation>[];
    for (final item in result) {
      var itemOwner = _ownerFromPayload(item);
      if (itemOwner == null && item.entityType == 'ticket') {
        itemOwner = await _ticketOwner(item);
      }
      if (itemOwner == ownerUid) owned.add(item);
    }
    return owned;
  }

  Future<int> pendingCount({String? ownerUid}) async =>
      (await pending(ownerUid: ownerUid)).length;

  Future<String?> _ticketOwner(SyncOperation item) async {
    final registrationId = _payload(item)['registration_id'];
    if (registrationId is! String || registrationId.isEmpty) return null;
    final rows = await database.query(
      DatabaseConstants.registrations,
      columns: ['user_id'],
      where: 'id = ?',
      whereArgs: [registrationId],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['user_id'] as String?;
  }

  String? _ownerFromPayload(SyncOperation item) {
    final payload = _payload(item);
    for (final key in const ['owner_uid', 'user_id', 'organizer_id']) {
      final value = payload[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  Map<String, Object?> _payload(SyncOperation item) {
    try {
      final decoded = jsonDecode(item.payloadJson);
      return decoded is Map ? Map<String, Object?>.from(decoded) : const {};
    } on FormatException {
      return const {};
    }
  }

  Future<void> markInFlight(String id, int attempts) async => database.update(
    DatabaseConstants.syncOperations,
    {
      'status': SyncOperationStatus.inFlight.storageName,
      'attempts': attempts,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    },
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<void> markFailed(String id, String message) async => database.update(
    DatabaseConstants.syncOperations,
    {
      'status': SyncOperationStatus.failed.name,
      'last_error': message,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    },
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<void> markCompleted(String id) async => database.update(
    DatabaseConstants.syncOperations,
    {
      'status': SyncOperationStatus.completed.name,
      'last_error': null,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    },
    where: 'id = ?',
    whereArgs: [id],
  );
}
