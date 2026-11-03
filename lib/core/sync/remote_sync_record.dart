/// A validated, owner-scoped record downloaded from Firestore.
final class RemoteSyncRecord {
  const RemoteSyncRecord({
    required this.documentId,
    required this.ownerUid,
    required this.entityType,
    required this.entityId,
    required this.payload,
    required this.deleted,
    required this.updatedAt,
    required this.createdAt,
    required this.syncId,
  });

  final String documentId;
  final String ownerUid;
  final String entityType;
  final String entityId;
  final Map<String, Object?> payload;
  final bool deleted;
  final DateTime updatedAt;
  final DateTime createdAt;
  final String syncId;
}

/// One paginated response from the private sync-record collection.
final class RemoteSyncPage {
  const RemoteSyncPage({
    required this.records,
    required this.cursor,
    required this.hasMore,
  });

  final List<RemoteSyncRecord> records;
  final String? cursor;
  final bool hasMore;
}

/// Optional download capability implemented by bidirectional adapters.
abstract interface class RemotePullAdapter {
  Future<RemoteSyncPage> pullPage({
    required String ownerUid,
    String? afterDocumentId,
    int limit = 100,
  });
}
