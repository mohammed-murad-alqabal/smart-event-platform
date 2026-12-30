import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../database/database_constants.dart';
import '../database/local_database.dart';

final class CloudOutboxFailure implements Exception {
  const CloudOutboxFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

final class CloudOutboxService {
  CloudOutboxService(this.database);
  final LocalDatabase database;

  Future<void> enqueue({
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, Object?> payload,
  }) async {
    if (!const {'create', 'update', 'delete'}.contains(operation)) {
      throw CloudOutboxFailure('عملية المزامنة غير صالحة: $operation');
    }
    final now = DateTime.now().toUtc();
    await database.insert(DatabaseConstants.syncOperations, {
      'id': _id(),
      'entity_type': entityType,
      'entity_id': entityId,
      'operation': operation,
      'payload_json': jsonEncode(_jsonSafe(payload)),
      'status': 'pending',
      'attempts': 0,
      'last_error': null,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    });
  }

  Future<int> drain({required String uid}) async {
    if (Firebase.apps.isEmpty ||
        firebase_auth.FirebaseAuth.instance.currentUser?.uid != uid) {
      return 0;
    }
    final rows = await database.query(
      DatabaseConstants.syncOperations,
      where: 'status IN (?, ?)',
      whereArgs: const ['pending', 'failed'],
      orderBy: 'created_at ASC',
      limit: 100,
    );
    var completed = 0;
    for (final row in rows) {
      final id = row['id']! as String;
      final now = DateTime.now().toUtc();
      await database.update(
        DatabaseConstants.syncOperations,
        {'status': 'in_flight', 'updated_at': now.toIso8601String()},
        where: 'id = ?',
        whereArgs: [id],
      );
      try {
        await _apply(row);
        await database.update(
          DatabaseConstants.syncOperations,
          {
            'status': 'completed',
            'last_error': null,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [id],
        );
        completed++;
      } catch (error) {
        await database.update(
          DatabaseConstants.syncOperations,
          {
            'status': 'failed',
            'attempts': ((row['attempts'] as num?)?.toInt() ?? 0) + 1,
            'last_error': error.toString(),
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    }
    return completed;
  }

  Future<void> _apply(Map<String, Object?> row) async {
    final operation = row['operation']! as String;
    final entityType = row['entity_type']! as String;
    final entityId = row['entity_id']! as String;
    final payload = _restorePayload(
      jsonDecode(row['payload_json']! as String) as Map<String, dynamic>,
    );
    final firestore = FirebaseFirestore.instance;

    if (operation == 'delete') {
      switch (entityType) {
        case 'public_event':
          await firestore.collection('public_events').doc(entityId).delete();
          return;
        case 'public_session':
          await firestore.collection('public_sessions').doc(entityId).delete();
          return;
        case 'session_attachment':
          await _deleteAttachment(entityId, payload);
          return;
      }
    }

    switch (entityType) {
      case 'public_event':
        await firestore
            .collection('public_events')
            .doc(entityId)
            .set(payload, SetOptions(merge: true));
        return;
      case 'public_session':
        await firestore
            .collection('public_sessions')
            .doc(entityId)
            .set(payload, SetOptions(merge: true));
        return;
      case 'account_registration':
      case 'account_ticket':
      case 'attendance':
        final uid = payload['uid'] as String?;
        if (uid == null || uid.isEmpty) {
          throw const CloudOutboxFailure('سجل المزامنة بلا معرف حساب.');
        }
        final collection = switch (entityType) {
          'account_registration' => 'registrations',
          'account_ticket' => 'tickets',
          _ => 'attendance',
        };
        await firestore
            .collection('accounts')
            .doc(uid)
            .collection(collection)
            .doc(entityId)
            .set(payload, SetOptions(merge: true));
        return;
      case 'session_attachment':
        await _uploadAttachment(entityId, payload);
        return;
    }
    throw CloudOutboxFailure('نوع مزامنة غير مدعوم: $entityType');
  }

  Future<void> _uploadAttachment(
    String entityId,
    Map<String, dynamic> payload,
  ) async {
    final uid = payload['uid'] as String?;
    final relativePath = payload['relativePath'] as String?;
    if (uid == null || relativePath == null) {
      throw const CloudOutboxFailure('بيانات مرفق المزامنة ناقصة.');
    }
    final support = await getApplicationSupportDirectory();
    final file = File('${support.path}/$relativePath');
    if (!await file.exists()) {
      throw CloudOutboxFailure('المرفق المحلي غير موجود: $entityId');
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty || bytes.length > 25 * 1024 * 1024) {
      throw const CloudOutboxFailure('حجم المرفق غير صالح للمزامنة.');
    }
    final sessionId = payload['sessionId'] as String? ?? 'unknown';
    final fileName = payload['fileName'] as String? ?? entityId;
    final safeName = fileName.replaceAll(RegExp(r'[^\w.\-]'), '_');
    await FirebaseStorage.instance
        .ref('session_attachments/$uid/$sessionId/$safeName')
        .putData(
          Uint8List.fromList(bytes),
          SettableMetadata(
            contentType: payload['mimeType'] as String?,
            customMetadata: {
              'entityId': entityId,
              'sha256': payload['sha256'] as String? ?? '',
            },
          ),
        );
  }

  Future<void> _deleteAttachment(
    String entityId,
    Map<String, dynamic> payload,
  ) async {
    final uid = payload['uid'] as String?;
    final sessionId = payload['sessionId'] as String?;
    final fileName = payload['fileName'] as String?;
    if (uid != null && sessionId != null && fileName != null) {
      await FirebaseStorage.instance
          .ref('session_attachments/$uid/$sessionId/$fileName')
          .delete();
      return;
    }
    final metadata = await database.query(
      DatabaseConstants.sessionAttachments,
      where: 'id = ?',
      whereArgs: [entityId],
      limit: 1,
    );
    if (metadata.isEmpty) return;
    final fallbackUid = firebase_auth.FirebaseAuth.instance.currentUser?.uid;
    if (fallbackUid == null) return;
    final fallbackSessionId = metadata.first['session_id']! as String;
    final fallbackFileName = metadata.first['file_name']! as String;
    await FirebaseStorage.instance
        .ref(
          'session_attachments/$fallbackUid/$fallbackSessionId/$fallbackFileName',
        )
        .delete();
  }

  static Map<String, dynamic> _jsonSafe(Map<String, Object?> payload) =>
      payload.map((key, value) => MapEntry(key, _jsonSafeValue(value)));

  static dynamic _jsonSafeValue(Object? value) {
    if (value is Timestamp) {
      return {'__timestamp': value.toDate().toUtc().toIso8601String()};
    }
    if (value is DateTime) {
      return {'__timestamp': value.toUtc().toIso8601String()};
    }
    if (value is List) {
      return value.map(_jsonSafeValue).toList();
    }
    if (value is Map) {
      return value.map((key, item) => MapEntry('$key', _jsonSafeValue(item)));
    }
    if (value == null || value is num || value is bool || value is String) {
      return value;
    }
    return null;
  }

  static Map<String, dynamic> _restorePayload(Map<String, dynamic> payload) =>
      payload.map((key, value) => MapEntry(key, _restoreValue(value)));

  static dynamic _restoreValue(dynamic value) {
    if (value is Map && value.length == 1 && value['__timestamp'] is String) {
      final parsed = DateTime.tryParse(value['__timestamp'] as String);
      return parsed == null ? null : Timestamp.fromDate(parsed.toUtc());
    }
    if (value is List) return value.map(_restoreValue).toList();
    if (value is Map) {
      return value.map((key, item) => MapEntry('$key', _restoreValue(item)));
    }
    return value;
  }

  static String _id() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return 'sync-${bytes.map((value) => value.toRadixString(16).padLeft(2, '0')).join()}';
  }
}
