import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../domain/entities/cloud_session_attachment.dart';
import '../../domain/repositories/session_attachment_cloud_gateway.dart';

final class FirebaseSessionAttachmentCloudGateway
    implements SessionAttachmentCloudGateway {
  FirebaseSessionAttachmentCloudGateway({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
    required FirebaseStorage storage,
    DateTime Function()? now,
  }) : _auth = auth,
       _firestore = firestore,
       _storage = storage,
       _now = now ?? DateTime.now;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;
  final DateTime Function() _now;

  static const _controlCollection = 'public_event_control';
  static const _maxFileSizeBytes = 25 * 1024 * 1024;
  static const _allowedExtensions = {'pdf', 'ppt', 'pptx'};

  @override
  Future<AttachmentCloudConsent> readConsent(String eventId) async {
    _validateEventId(eventId);
    final uid = _requireUid();
    final snapshot = await _firestore
        .collection(_controlCollection)
        .doc(eventId)
        .get();
    if (!snapshot.exists) {
      return const AttachmentCloudConsent(available: false, enabled: false);
    }
    final data = snapshot.data()!;
    if (data['ownerUid'] != uid || data['eventId'] != eventId) {
      throw const SessionAttachmentCloudException(
        'لا تملك صلاحية إدارة التخزين السحابي لهذه الفعالية.',
      );
    }
    final consentedAt = data['sessionAttachmentsConsentedAt'];
    return AttachmentCloudConsent(
      available: true,
      enabled:
          data['sessionAttachmentsEnabled'] == true &&
          data['sessionAttachmentsConsentVersion'] == 'v1' &&
          consentedAt is Timestamp,
      consentedAt: consentedAt is Timestamp ? consentedAt.toDate() : null,
    );
  }

  @override
  Future<void> setConsent(String eventId, {required bool enabled}) async {
    final consent = await readConsent(eventId);
    if (!consent.available) {
      throw const SessionAttachmentCloudException(
        'يجب نشر الفعالية في الكتالوج العام قبل تفعيل النسخ السحابي.',
      );
    }
    final values = <String, Object?>{
      'sessionAttachmentsEnabled': enabled,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (enabled) {
      values['sessionAttachmentsConsentVersion'] = 'v1';
      values['sessionAttachmentsConsentedAt'] = FieldValue.serverTimestamp();
    }
    await _firestore.collection(_controlCollection).doc(eventId).update(values);
  }

  @override
  Future<List<CloudSessionAttachment>> listForSession({
    required String eventId,
    required String sessionId,
  }) async {
    _validateEventId(eventId);
    _validateSessionId(sessionId);
    _requireUid();
    final result = await _storage
        .ref(_sessionFolder(eventId, sessionId))
        .listAll();
    final files = <CloudSessionAttachment>[];
    for (final reference in result.items) {
      try {
        final metadata = await reference.getMetadata();
        final descriptor = _descriptorFromMetadata(
          eventId,
          sessionId,
          reference.fullPath,
          metadata,
        );
        if (descriptor != null) files.add(descriptor);
      } on FirebaseException catch (error) {
        if (error.code == 'unauthorized' || error.code == 'permission-denied') {
          rethrow;
        }
        if (error.code == 'object-not-found') continue;
        rethrow;
      }
    }
    files.sort(
      (a, b) => a.fileName.toLowerCase().compareTo(b.fileName.toLowerCase()),
    );
    return files;
  }

  @override
  Future<void> upload(
    CloudSessionAttachment attachment,
    Uint8List bytes,
  ) async {
    _requireUid();
    _validateDescriptor(attachment);
    if (bytes.isEmpty ||
        bytes.length > _maxFileSizeBytes ||
        bytes.length != attachment.sizeBytes) {
      throw const SessionAttachmentCloudException(
        'حجم الملف لا يطابق حد النقل المسموح.',
      );
    }
    final target = _storage.ref(attachment.storagePath);
    await target.putData(
      bytes,
      SettableMetadata(
        contentType: attachment.mimeType,
        customMetadata: {
          'eventId': attachment.eventId,
          'sessionId': attachment.sessionId,
          'attachmentId': attachment.id,
          'extension': attachment.extension,
          'sha256': attachment.sha256,
          'fileName': attachment.fileName,
        },
      ),
    );
  }

  @override
  Future<Uint8List> download(CloudSessionAttachment attachment) async {
    _requireUid();
    _validateDescriptor(attachment);
    final bytes = await _storage
        .ref(attachment.storagePath)
        .getData(_maxFileSizeBytes);
    if (bytes == null ||
        bytes.isEmpty ||
        bytes.length != attachment.sizeBytes) {
      throw const SessionAttachmentCloudException(
        'تعذر التحقق من حجم الملف السحابي.',
      );
    }
    return bytes;
  }

  @override
  Future<void> delete(CloudSessionAttachment attachment) async {
    _requireUid();
    _validateDescriptor(attachment);
    await _storage.ref(attachment.storagePath).delete();
  }

  CloudSessionAttachment? _descriptorFromMetadata(
    String eventId,
    String sessionId,
    String storagePath,
    FullMetadata metadata,
  ) {
    final custom = metadata.customMetadata;
    if (custom == null) return null;
    final id = custom['attachmentId'];
    final extension = custom['extension'];
    final fileName = custom['fileName'];
    final sha = custom['sha256'];
    final size = metadata.size;
    if (custom['eventId'] != eventId ||
        custom['sessionId'] != sessionId ||
        id == null ||
        !_validIdentifier(id) ||
        extension == null ||
        !_allowedExtensions.contains(extension) ||
        fileName == null ||
        fileName.isEmpty ||
        fileName.length > 240 ||
        sha == null ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(sha) ||
        size == null ||
        size < 1 ||
        size > _maxFileSizeBytes ||
        storagePath != _objectPath(eventId, sessionId, id, extension)) {
      return null;
    }
    final expectedMime = _mimeType(extension);
    if (metadata.contentType != expectedMime ||
        _extensionOf(fileName) != extension) {
      return null;
    }
    return CloudSessionAttachment(
      eventId: eventId,
      sessionId: sessionId,
      id: id,
      fileName: fileName,
      extension: extension,
      mimeType: expectedMime,
      sizeBytes: size,
      sha256: sha,
      storagePath: storagePath,
      uploadedAt: metadata.timeCreated ?? _now().toUtc(),
    );
  }

  void _validateDescriptor(CloudSessionAttachment attachment) {
    _validateEventId(attachment.eventId);
    _validateSessionId(attachment.sessionId);
    if (!_validIdentifier(attachment.id) ||
        !_allowedExtensions.contains(attachment.extension) ||
        !_validSha(attachment.sha256) ||
        attachment.fileName.isEmpty ||
        attachment.fileName.length > 240 ||
        _extensionOf(attachment.fileName) != attachment.extension ||
        attachment.mimeType != _mimeType(attachment.extension) ||
        attachment.storagePath !=
            _objectPath(
              attachment.eventId,
              attachment.sessionId,
              attachment.id,
              attachment.extension,
            )) {
      throw const SessionAttachmentCloudException(
        'بيانات المرفق السحابي غير متطابقة.',
      );
    }
  }

  static String _objectPath(
    String eventId,
    String sessionId,
    String attachmentId,
    String extension,
  ) =>
      'events/$eventId/session_attachments/$sessionId/$attachmentId.$extension';

  static String _sessionFolder(String eventId, String sessionId) =>
      'events/$eventId/session_attachments/$sessionId';

  static String _mimeType(String extension) => switch (extension) {
    'pdf' => 'application/pdf',
    'ppt' => 'application/vnd.ms-powerpoint',
    'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    _ => 'application/octet-stream',
  };

  static String _extensionOf(String fileName) {
    final dot = fileName.lastIndexOf('.');
    return dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
  }

  static bool _validIdentifier(String value) =>
      RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(value);

  static bool _validSha(String value) =>
      RegExp(r'^[a-f0-9]{64}$').hasMatch(value);

  static void _validateEventId(String value) {
    if (value.isEmpty || value.contains('/') || value.length > 128) {
      throw const SessionAttachmentCloudException('معرف الفعالية غير صالح.');
    }
  }

  static void _validateSessionId(String value) {
    if (!_validIdentifier(value)) {
      throw const SessionAttachmentCloudException('معرف الجلسة غير صالح.');
    }
  }

  String _requireUid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.trim().isEmpty) {
      throw const SessionAttachmentCloudException(
        'سجل الدخول قبل استخدام المرفقات السحابية.',
      );
    }
    return uid;
  }
}
