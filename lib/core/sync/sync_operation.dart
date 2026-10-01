enum SyncOperationType { create, update, delete }
enum SyncOperationStatus { pending, inFlight, failed, completed }

extension SyncOperationStatusStorage on SyncOperationStatus {
  String get storageName => this == SyncOperationStatus.inFlight ? 'in_flight' : name;
}

SyncOperationStatus syncOperationStatusFromStorage(String value) => value == 'in_flight' ? SyncOperationStatus.inFlight : SyncOperationStatus.values.byName(value);

final class SyncOperation {
  const SyncOperation({required this.id, required this.entityType, required this.entityId, required this.operation, required this.payloadJson, required this.status, required this.attempts, this.lastError, required this.createdAt, required this.updatedAt});
  final String id;
  final String entityType;
  final String entityId;
  final SyncOperationType operation;
  final String payloadJson;
  final SyncOperationStatus status;
  final int attempts;
  final String? lastError;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory SyncOperation.fromMap(Map<String, Object?> map) => SyncOperation(id: map['id']! as String, entityType: map['entity_type']! as String, entityId: map['entity_id']! as String, operation: SyncOperationType.values.byName(map['operation']! as String), payloadJson: map['payload_json']! as String, status: syncOperationStatusFromStorage(map['status']! as String), attempts: map['attempts']! as int, lastError: map['last_error'] as String?, createdAt: DateTime.parse(map['created_at']! as String), updatedAt: DateTime.parse(map['updated_at']! as String));
  Map<String, Object?> toMap() => {'id': id, 'entity_type': entityType, 'entity_id': entityId, 'operation': operation.name, 'payload_json': payloadJson, 'status': status.storageName, 'attempts': attempts, 'last_error': lastError, 'created_at': createdAt.toIso8601String(), 'updated_at': updatedAt.toIso8601String()};
}
