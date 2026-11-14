import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../database/database_constants.dart';
import '../database/local_database.dart';
import 'sync_operation.dart';

final class SyncQueueRepository {
  const SyncQueueRepository(this.database);

  static int _sequence = 0;
  static const Duration syncLeaseDuration = Duration(minutes: 15);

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

  /// Atomically acquires a local per-UID lease across independent SQLite
  /// connections. Expired or malformed leases can be safely reclaimed.
  Future<bool> tryAcquireSyncLease({
    required String ownerUid,
    required String leaseToken,
    DateTime? now,
    Duration duration = syncLeaseDuration,
  }) async {
    _validateLeaseArguments(ownerUid, leaseToken, duration);
    final instant = (now ?? DateTime.now()).toUtc();
    final key = _syncLeaseKey(ownerUid);
    for (var attempt = 0; attempt < 4; attempt++) {
      try {
        return await database.transaction((tx) async {
          final current = await _readLease(tx, key);
          final expiresAt = _leaseExpiry(current);
          if (expiresAt != null && expiresAt.isAfter(instant)) return false;

          await tx.insert(DatabaseConstants.syncMetadata, {
            'key': key,
            'value': jsonEncode({
              'lease_token': leaseToken,
              'expires_at': instant.add(duration).toIso8601String(),
            }),
            'updated_at': instant.toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
          return true;
        });
      } on DatabaseException catch (error) {
        if (!_isSqliteBusy(error)) rethrow;
        if (attempt == 3) return false;
        await Future<void>.delayed(Duration(milliseconds: 10 << attempt));
      }
    }
    return false;
  }

  bool _isSqliteBusy(DatabaseException error) {
    final resultCode = error.getResultCode();
    if (resultCode == null) return false;
    final primaryCode = resultCode & 0xff;
    return primaryCode == 5 || primaryCode == 6;
  }

  /// Extends the lease only if the caller still owns its token.
  Future<bool> renewSyncLease({
    required String ownerUid,
    required String leaseToken,
    DateTime? now,
    Duration duration = syncLeaseDuration,
  }) async {
    _validateLeaseArguments(ownerUid, leaseToken, duration);
    final instant = (now ?? DateTime.now()).toUtc();
    final key = _syncLeaseKey(ownerUid);
    return database.transaction((tx) async {
      final current = await _readLease(tx, key);
      if (current?['lease_token'] != leaseToken) return false;
      final updated = await tx.update(
        DatabaseConstants.syncMetadata,
        {
          'value': jsonEncode({
            'lease_token': leaseToken,
            'expires_at': instant.add(duration).toIso8601String(),
          }),
          'updated_at': instant.toIso8601String(),
        },
        where: 'key = ?',
        whereArgs: [key],
      );
      return updated == 1;
    });
  }

  /// A stale worker cannot release a newer worker's lease.
  Future<bool> releaseSyncLease({
    required String ownerUid,
    required String leaseToken,
  }) async {
    _validateLeaseArguments(ownerUid, leaseToken, syncLeaseDuration);
    final key = _syncLeaseKey(ownerUid);
    return database.transaction((tx) async {
      final current = await _readLease(tx, key);
      if (current?['lease_token'] != leaseToken) return false;
      final deleted = await tx.delete(
        DatabaseConstants.syncMetadata,
        where: 'key = ?',
        whereArgs: [key],
      );
      return deleted == 1;
    });
  }

  Future<Map<String, Object?>?> _readLease(
    Transaction transaction,
    String key,
  ) async {
    final rows = await transaction.query(
      DatabaseConstants.syncMetadata,
      columns: const ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty || rows.first['value'] is! String) return null;
    try {
      final decoded = jsonDecode(rows.first['value']! as String);
      return decoded is Map ? Map<String, Object?>.from(decoded) : null;
    } on FormatException {
      return null;
    }
  }

  DateTime? _leaseExpiry(Map<String, Object?>? lease) {
    final value = lease?['expires_at'];
    if (value is! String) return null;
    try {
      return DateTime.parse(value).toUtc();
    } on FormatException {
      return null;
    }
  }

  String _syncLeaseKey(String ownerUid) => 'sync-lease:$ownerUid';

  void _validateLeaseArguments(
    String ownerUid,
    String leaseToken,
    Duration duration,
  ) {
    if (ownerUid.trim().isEmpty || leaseToken.trim().isEmpty) {
      throw ArgumentError('يتطلب قفل المزامنة UID ورمز lease غير فارغين.');
    }
    if (duration <= Duration.zero) {
      throw ArgumentError.value(duration, 'duration');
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

  /// Reverts an unsent row only while this run still owns the lease.
  Future<bool> releaseUnsent(
    String id, {
    required int attempts,
    required String ownerUid,
    required String leaseToken,
  }) async {
    _validateLeaseArguments(ownerUid, leaseToken, syncLeaseDuration);
    return database.transaction((tx) async {
      final lease = await _readLease(tx, _syncLeaseKey(ownerUid));
      if (lease?['lease_token'] != leaseToken) return false;
      final updated = await tx.update(
        DatabaseConstants.syncOperations,
        {
          'status': SyncOperationStatus.pending.name,
          'attempts': attempts,
          'last_error': null,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ? AND status = ?',
        whereArgs: [id, SyncOperationStatus.inFlight.storageName],
      );
      return updated == 1;
    });
  }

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
