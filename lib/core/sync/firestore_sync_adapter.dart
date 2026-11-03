import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'sync_manager.dart';
import 'sync_operation.dart';
import 'remote_sync_record.dart';

/// Supplies the currently authenticated Firebase user id.
abstract interface class SyncIdentity {
  String? get currentUserId;
}

/// Default identity backed by the Firebase Auth singleton.
final class FirebaseSyncIdentity implements SyncIdentity {
  FirebaseSyncIdentity([FirebaseAuth? auth])
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  @override
  String? get currentUserId => _auth.currentUser?.uid;
}

/// Minimal document store used by [FirestoreSyncAdapter].
///
/// Keeping this interface small makes the adapter unit-testable without
/// initializing the Firebase plugins or contacting a real project.
abstract interface class FirestoreSyncStore {
  Future<Map<String, Object?>?> read(String path);
  Future<void> set(String path, Map<String, Object?> data);
  Future<List<Map<String, Object?>>> listPage(
    String uid, {
    String? afterDocumentId,
    required int limit,
  });
}

/// Firestore-backed implementation of [FirestoreSyncStore].
final class FirebaseFirestoreSyncStore implements FirestoreSyncStore {
  FirebaseFirestoreSyncStore([FirebaseFirestore? firestore])
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  @override
  Future<Map<String, Object?>?> read(String path) async {
    final snapshot = await _firestore.doc(path).get();
    final data = snapshot.data();
    return data == null ? null : Map<String, Object?>.from(data);
  }

  @override
  Future<void> set(String path, Map<String, Object?> data) async {
    await _firestore.doc(path).set(data);
  }

  @override
  Future<List<Map<String, Object?>>> listPage(
    String uid, {
    String? afterDocumentId,
    required int limit,
  }) async {
    Query<Map<String, dynamic>> query = _firestore
        .collection('users/$uid/sync_records')
        .where('owner_uid', isEqualTo: uid)
        .orderBy(FieldPath.documentId)
        .limit(limit);
    if (afterDocumentId != null) {
      query = query.startAfter([afterDocumentId]);
    }
    final snapshot = await query.get();
    return snapshot.docs
        .map(
          (document) => <String, Object?>{
            'document_id': document.id,
            ...document.data(),
          },
        )
        .toList(growable: false);
  }
}

class FirestoreSyncException implements Exception {
  const FirestoreSyncException(this.message);
  final String message;

  @override
  String toString() => message;
}

final class SyncAuthenticationException extends FirestoreSyncException {
  const SyncAuthenticationException()
    : super('لا يمكن مزامنة السجل دون مستخدم Firebase مسجل.');
}

final class SyncPayloadException extends FirestoreSyncException {
  const SyncPayloadException(String message) : super(message);
}

final class SyncUnknownEntityException extends SyncPayloadException {
  const SyncUnknownEntityException(String entityType)
    : super('كيان المزامنة غير مسموح: $entityType.');
}

final class SyncOwnershipException extends SyncPayloadException {
  const SyncOwnershipException()
    : super('مالك سجل المزامنة مفقود أو لا يطابق مستخدم Firebase المسجل.');
}

/// Writes private, per-user sync records under
/// `users/{uid}/sync_records/{deterministicRecordId}`.
final class FirestoreRemoteSyncAdapter
    implements RemoteSyncAdapter, RemotePullAdapter {
  /// Production constructor. Firebase is not touched until [push] is called.
  FirestoreRemoteSyncAdapter({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
  }) : _currentUserId = (() => auth.currentUser?.uid),
       _store = FirebaseFirestoreSyncStore(firestore);

  /// Test constructor; it never initializes a Firebase plugin or network.
  FirestoreRemoteSyncAdapter.forTesting({
    required FirestoreSyncStore store,
    String? Function()? ownerResolver,
    SyncIdentity? identity,
  }) : _currentUserId =
           ownerResolver ??
           (identity == null ? (() => null) : (() => identity.currentUserId)),
       _store = store;

  static const allowedEntityTypes = <String>{
    'event',
    'session',
    'registration',
    'ticket',
    'saved_session',
    'contact',
    'attendance',
    'rating',
    'room',
    'speaker',
  };
  static const maxPullPageSize = 500;

  final String? Function() _currentUserId;
  final FirestoreSyncStore _store;

  /// Exposed for tests and callers that need to address the same record.
  static String documentIdFor({
    required String entityType,
    required String entityId,
  }) {
    final encoded = base64UrlEncode(utf8.encode('$entityType\u0000$entityId'))
        .replaceAll('=', '');
    return 'sync_$encoded';
  }

  static String documentPathFor({
    required String uid,
    required String entityType,
    required String entityId,
  }) =>
      'users/$uid/sync_records/${documentIdFor(entityType: entityType, entityId: entityId)}';

  @override
  Future<void> push(SyncOperation operation) async {
    final uid = _currentUserId();
    if (uid == null || uid.isEmpty) throw const SyncAuthenticationException();

    if (!allowedEntityTypes.contains(operation.entityType)) {
      throw SyncUnknownEntityException(operation.entityType);
    }
    if (operation.entityId.isEmpty || operation.entityId.length > 512) {
      throw const SyncPayloadException('معرّف كيان المزامنة غير صالح.');
    }

    final payload = _decodePayload(operation.payloadJson);
    _validateOwner(payload, uid);
    _validateEntityPayload(operation.entityType, payload);
    if (payload['id'] != operation.entityId) {
      throw const SyncPayloadException('معرّف الحمولة لا يطابق entityId.');
    }
    var updatedAt = _updatedAt(payload, operation.updatedAt);
    final path = documentPathFor(
      uid: uid,
      entityType: operation.entityType,
      entityId: operation.entityId,
    );
    final current = await _store.read(path);
    if (current != null) {
      final remoteUpdatedAt = _storedUpdatedAt(current);
      final remoteSyncId = current['syncId'] as String? ?? '';
      if (operation.entityType == 'ticket') {
        final remotePayload = current['payload'];
        final remoteStatus = remotePayload is Map
            ? remotePayload['status']
            : null;
        final localRank = _ticketStatusRank(payload['status']);
        final remoteRank = _ticketStatusRank(remoteStatus);
        if (localRank < remoteRank) return;
        if (localRank > remoteRank && !updatedAt.isAfter(remoteUpdatedAt)) {
          updatedAt = remoteUpdatedAt.add(const Duration(microseconds: 1));
        }
      }
      final timeOrder = remoteUpdatedAt.compareTo(updatedAt);
      if (timeOrder > 0 ||
          (timeOrder == 0 && remoteSyncId.compareTo(operation.id) > 0)) {
        return;
      }
    }

    final record = <String, Object?>{
      'owner_uid': uid,
      'entityType': operation.entityType,
      'entityId': operation.entityId,
      'payload': payload,
      'payloadJson': operation.payloadJson,
      'deleted': operation.operation == SyncOperationType.delete,
      'updatedAt': updatedAt,
      'createdAt': operation.createdAt.toUtc(),
      'syncId': operation.id,
    };
    await _store.set(path, record);
  }

  @override
  Future<RemoteSyncPage> pullPage({
    required String ownerUid,
    String? afterDocumentId,
    int limit = 100,
  }) async {
    final uid = _currentUserId();
    if (uid == null || uid.isEmpty || uid.startsWith('guest-')) {
      throw const SyncAuthenticationException();
    }
    if (ownerUid != uid) throw const SyncOwnershipException();
    if (limit < 1 || limit > maxPullPageSize) {
      throw const SyncPayloadException('حجم صفحة الاستعادة غير صالح.');
    }

    final documents = await _store.listPage(
      uid,
      afterDocumentId: afterDocumentId,
      limit: limit,
    );
    final records = documents
        .map((document) => _parseRemoteRecord(document, uid))
        .toList(growable: false);
    return RemoteSyncPage(
      records: records,
      cursor: records.isEmpty ? afterDocumentId : records.last.documentId,
      hasMore: documents.length == limit,
    );
  }

  RemoteSyncRecord _parseRemoteRecord(
    Map<String, Object?> document,
    String uid,
  ) {
    final documentId = document['document_id'];
    final ownerUid = document['owner_uid'];
    final entityType = document['entityType'];
    final entityId = document['entityId'];
    final rawPayload = document['payload'];
    final deleted = document['deleted'];
    final syncId = document['syncId'];
    if (documentId is! String ||
        documentId.isEmpty ||
        ownerUid is! String ||
        ownerUid != uid ||
        entityType is! String ||
        !allowedEntityTypes.contains(entityType) ||
        entityId is! String ||
        entityId.isEmpty ||
        entityId.length > 512 ||
        rawPayload is! Map ||
        deleted is! bool ||
        syncId is! String ||
        syncId.isEmpty ||
        syncId.length > 256) {
      throw const SyncPayloadException(
        'سجل الاستعادة غير صالح أو لا يطابق المالك.',
      );
    }
    final payload = <String, Object?>{};
    for (final entry in rawPayload.entries) {
      if (entry.key is! String) {
        throw const SyncPayloadException(
          'مفاتيح سجل الاستعادة يجب أن تكون نصية.',
        );
      }
      payload[entry.key as String] = entry.value;
    }
    _validateOwner(payload, uid);
    _validateEntityPayload(entityType, payload);
    if (payload['id'] != entityId) {
      throw const SyncPayloadException(
        'معرّف الكيان لا يطابق حمولة الاستعادة.',
      );
    }
    final expectedDocumentId = documentIdFor(
      entityType: entityType,
      entityId: entityId,
    );
    if (documentId != expectedDocumentId) {
      throw const SyncPayloadException('مسار مستند الاستعادة غير متسق.');
    }
    return RemoteSyncRecord(
      documentId: documentId,
      ownerUid: uid,
      entityType: entityType,
      entityId: entityId,
      payload: payload,
      deleted: deleted,
      updatedAt: _readRemoteDate(document['updatedAt'], 'updatedAt'),
      createdAt: _readRemoteDate(document['createdAt'], 'createdAt'),
      syncId: syncId,
    );
  }

  DateTime _readRemoteDate(Object? raw, String field) {
    if (raw is DateTime) return raw.toUtc();
    if (raw is Timestamp) return raw.toDate().toUtc();
    if (raw is String) {
      try {
        return DateTime.parse(raw).toUtc();
      } on FormatException {
        throw SyncPayloadException('$field ليس تاريخاً صالحاً.');
      }
    }
    if (raw is int) {
      return DateTime.fromMillisecondsSinceEpoch(raw, isUtc: true);
    }
    throw SyncPayloadException('$field ليس تاريخاً صالحاً.');
  }

  Map<String, Object?> _decodePayload(String json) {
    final decoded = jsonDecode(json);
    if (decoded is! Map) {
      throw const SyncPayloadException(
        'حمولة المزامنة يجب أن تكون كائناً JSON.',
      );
    }
    final payload = <String, Object?>{};
    for (final entry in decoded.entries) {
      if (entry.key is! String) {
        throw const SyncPayloadException(
          'مفاتيح حمولة المزامنة يجب أن تكون نصية.',
        );
      }
      payload[entry.key as String] = entry.value;
    }
    return payload;
  }

  void _validateOwner(Map<String, Object?> payload, String uid) {
    const ownerFields = <String>['owner_uid', 'user_id', 'organizer_id'];
    final owners = <String>[];
    for (final field in ownerFields) {
      if (!payload.containsKey(field)) continue;
      final value = payload[field];
      if (value is! String || value.isEmpty)
        throw const SyncOwnershipException();
      owners.add(value);
    }
    if (owners.isEmpty || owners.any((owner) => owner != uid)) {
      throw const SyncOwnershipException();
    }
  }

  void _validateEntityPayload(String entityType, Map<String, Object?> payload) {
    if (entityType == 'ticket' && _ticketStatusRank(payload['status']) < 0) {
      throw const SyncPayloadException('حالة التذكرة غير صالحة للمزامنة.');
    }
  }

  int _ticketStatusRank(Object? status) => switch (status) {
    'issued' => 0,
    'expired' => 1,
    'cancelled' => 2,
    'used' => 3,
    _ => -1,
  };

  DateTime _updatedAt(Map<String, Object?> payload, DateTime fallback) {
    final raw = payload['updatedAt'] ?? payload['updated_at'];
    if (raw == null) return fallback.toUtc();
    if (raw is DateTime) return raw.toUtc();
    if (raw is String) {
      try {
        return DateTime.parse(raw).toUtc();
      } on FormatException {
        throw const SyncPayloadException('updatedAt ليس تاريخاً صالحاً.');
      }
    }
    if (raw is int)
      return DateTime.fromMillisecondsSinceEpoch(raw, isUtc: true);
    throw const SyncPayloadException('updatedAt ليس تاريخاً صالحاً.');
  }

  DateTime _storedUpdatedAt(Map<String, Object?> record) {
    final raw = record['updatedAt'];
    if (raw is DateTime) return raw.toUtc();
    if (raw is Timestamp) return raw.toDate().toUtc();
    if (raw is String) {
      try {
        return DateTime.parse(raw).toUtc();
      } on FormatException {
        return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      }
    }
    if (raw is int)
      return DateTime.fromMillisecondsSinceEpoch(raw, isUtc: true);
    return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }
}

/// Compatibility alias for early callers; new code should use
/// [FirestoreRemoteSyncAdapter].
typedef FirestoreSyncAdapter = FirestoreRemoteSyncAdapter;
