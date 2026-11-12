import 'package:crypto/crypto.dart';

import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../domain/entities/cloud_session_attachment.dart';
import '../../domain/entities/session_attachment.dart';
import '../../domain/repositories/session_attachment_cloud_gateway.dart';
import '../../domain/repositories/session_attachment_repository.dart';
import 'session_attachment_file_store.dart';
import '../models/session_attachment_model.dart';

final class SessionAttachmentCloudService {
  SessionAttachmentCloudService({
    required LocalDatabase database,
    required SessionAttachmentRepository localRepository,
    required SessionAttachmentFileStore fileStore,
    required SessionAttachmentCloudGateway gateway,
    required String? userId,
    DateTime Function()? now,
  }) : _database = database,
       _localRepository = localRepository,
       _fileStore = fileStore,
       _gateway = gateway,
       _userId = userId,
       _now = now ?? DateTime.now;

  final LocalDatabase _database;
  final SessionAttachmentRepository _localRepository;
  final SessionAttachmentFileStore _fileStore;
  final SessionAttachmentCloudGateway _gateway;
  final String? _userId;
  final DateTime Function() _now;

  static const _maxFileSizeBytes = 25 * 1024 * 1024;
  static const _allowedExtensions = {'pdf', 'ppt', 'pptx'};

  Future<AttachmentCloudConsent> consentForOwner(String eventId) async {
    await _requireLocalOwner(eventId);
    return _gateway.readConsent(eventId);
  }

  Future<void> setConsent(String eventId, {required bool enabled}) async {
    await _requireLocalOwner(eventId);
    await _gateway.setConsent(eventId, enabled: enabled);
  }

  Future<List<CloudSessionAttachment>> listForSession({
    required String eventId,
    required String sessionId,
  }) async {
    await _requireSessionInEvent(eventId, sessionId);
    return _gateway.listForSession(eventId: eventId, sessionId: sessionId);
  }

  Future<void> upload({
    required String eventId,
    required String sessionId,
    required String attachmentId,
  }) async {
    await _requireLocalOwner(eventId);
    await _requireSessionInEvent(eventId, sessionId);
    final consent = await _gateway.readConsent(eventId);
    if (!consent.available || !consent.enabled) {
      throw const SessionAttachmentCloudException(
        'فعّل موافقة التخزين السحابي لهذه الفعالية أولاً.',
      );
    }

    final rows = await _database.query(
      DatabaseConstants.sessionAttachments,
      where: 'id = ? AND session_id = ? AND status = ?',
      whereArgs: [attachmentId, sessionId, 'active'],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw const SessionAttachmentCloudException(
        'المرفق المحلي غير متاح للرفع.',
      );
    }
    final row = rows.single;
    final attachment = SessionAttachmentModel.fromMap(row);
    if (!_allowedExtensions.contains(attachment.extension) ||
        attachment.sizeBytes < 1 ||
        attachment.sizeBytes > _maxFileSizeBytes) {
      throw const SessionAttachmentCloudException(
        'حجم أو نوع المرفق لا يسمح بالرفع.',
      );
    }
    final bytes = await _fileStore.readBytes(row['relative_path']! as String);
    if (bytes.length != attachment.sizeBytes ||
        sha256.convert(bytes).toString() != attachment.sha256) {
      throw const SessionAttachmentCloudException(
        'تغير الملف المحلي؛ لم يُرفع محتوى لا يطابق بصمته المحفوظة.',
      );
    }
    await _gateway.upload(
      _descriptor(eventId, attachment, bytes.length),
      bytes,
    );
  }

  Future<SessionAttachment> download(CloudSessionAttachment remote) async {
    await _requireSessionInEvent(remote.eventId, remote.sessionId);
    if (remote.sizeBytes < 1 || remote.sizeBytes > _maxFileSizeBytes) {
      throw const SessionAttachmentCloudException(
        'حجم الملف السحابي خارج الحد المسموح.',
      );
    }
    final bytes = await _gateway.download(remote);
    if (sha256.convert(bytes).toString() != remote.sha256) {
      throw const SessionAttachmentCloudException(
        'لم تطابق بصمة الملف المنزّل بياناته السحابية.',
      );
    }
    return _localRepository.addDownloaded(remote, bytes);
  }

  Future<void> deleteCloud(CloudSessionAttachment remote) async {
    await _requireLocalOwner(remote.eventId);
    await _requireSessionInEvent(remote.eventId, remote.sessionId);
    await _gateway.delete(remote);
  }

  Future<void> _requireLocalOwner(String eventId) async {
    final uid = _userId?.trim();
    if (uid == null || uid.isEmpty || uid.startsWith('guest-')) {
      throw const SessionAttachmentCloudException(
        'يجب تسجيل الدخول بحساب منظم لاستخدام التخزين السحابي.',
      );
    }
    final event = await _database.findById(DatabaseConstants.events, eventId);
    if (event == null || event['organizer_id'] != uid) {
      throw const SessionAttachmentCloudException(
        'لا تملك هذه الفعالية محلياً لهذا الحساب.',
      );
    }
  }

  Future<void> _requireSessionInEvent(String eventId, String sessionId) async {
    final session = await _database.findById(
      DatabaseConstants.sessions,
      sessionId,
    );
    if (session == null || session['event_id'] != eventId) {
      throw const SessionAttachmentCloudException(
        'الجلسة لا تتبع الفعالية المحددة محلياً.',
      );
    }
  }

  CloudSessionAttachment _descriptor(
    String eventId,
    SessionAttachment attachment,
    int size,
  ) {
    final path =
        'events/$eventId/session_attachments/${attachment.sessionId}/${attachment.id}.${attachment.extension}';
    return CloudSessionAttachment(
      eventId: eventId,
      sessionId: attachment.sessionId,
      id: attachment.id,
      fileName: attachment.fileName,
      extension: attachment.extension,
      mimeType: attachment.mimeType,
      sizeBytes: size,
      sha256: attachment.sha256,
      storagePath: path,
      uploadedAt: _now().toUtc(),
    );
  }
}
