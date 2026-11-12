import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:path/path.dart' as p;

import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../domain/entities/cloud_session_attachment.dart';
import '../../domain/entities/session_attachment.dart';
import '../../domain/repositories/session_attachment_repository.dart';
import '../models/session_attachment_model.dart';
import '../services/session_attachment_file_store.dart';
import '../services/session_attachment_picker.dart';

class SessionAttachmentFailure implements Exception {
  const SessionAttachmentFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

final class SessionAttachmentRepositoryImpl
    implements SessionAttachmentRepository {
  SessionAttachmentRepositoryImpl({
    required this.database,
    required this.picker,
    required this.fileStore,
    DateTime Function()? now,
    String Function()? idGenerator,
  }) : _now = now ?? DateTime.now,
       _idGenerator = idGenerator ?? _randomId;

  final LocalDatabase database;
  final SessionAttachmentPicker picker;
  final SessionAttachmentFileStore fileStore;
  final DateTime Function() _now;
  final String Function() _idGenerator;

  static const maxFileSizeBytes =
      LocalSessionAttachmentFileStore.maxFileSizeBytes;
  static const allowedExtensions = <String>{'pdf', 'ppt', 'pptx'};
  static const _active = 'active';
  static const _pendingDelete = 'pending_delete';
  final Map<(String, String), Future<SessionAttachment>> _inFlightDownloads =
      {};
  Future<void> _mutationTail = Future<void>.value();

  @override
  Future<List<SessionAttachment>> listForSession(String sessionId) =>
      _withMutationLock(() async {
        try {
          await _reconcileOrphanFiles();
        } on Object {
          // A cleanup error must not hide otherwise readable local metadata.
        }
        final rows = await database.query(
          DatabaseConstants.sessionAttachments,
          where: 'session_id = ? AND status = ?',
          whereArgs: [sessionId, _active],
          orderBy: 'created_at ASC, id ASC',
        );
        final result = <SessionAttachment>[];
        for (final row in rows) {
          final model = SessionAttachmentModel.fromMap(row);
          final available = await fileStore.exists(
            row['relative_path']! as String,
          );
          result.add(model.withAvailability(available));
        }
        return result;
      });

  @override
  Future<SessionAttachment?> addFromPicker(String sessionId) =>
      _withMutationLock(() => _addFromPicker(sessionId));

  Future<SessionAttachment?> _addFromPicker(String sessionId) async {
    final session = await database.findById(
      DatabaseConstants.sessions,
      sessionId,
    );
    if (session == null) {
      throw const SessionAttachmentFailure('الجلسة غير موجودة محلياً.');
    }
    final source = await picker.pickOne();
    if (source == null) return null;

    final fileName = _safeDisplayName(source.name);
    final extension = p.extension(fileName).replaceFirst('.', '').toLowerCase();
    if (!allowedExtensions.contains(extension)) {
      throw const SessionAttachmentFailure(
        'الأنواع المسموحة هي PDF وPPT وPPTX فقط.',
      );
    }
    if (source.sizeBytes != null && source.sizeBytes! < 0) {
      throw const SessionAttachmentFailure('حجم الملف غير صالح.');
    }
    if (source.sizeBytes != null && source.sizeBytes! > maxFileSizeBytes) {
      throw const SessionAttachmentFailure('الحد الأقصى لحجم الملف هو 25 MiB.');
    }

    final id = _idGenerator();
    StoredSessionAttachmentFile? stored;
    try {
      stored = await fileStore.save(
        sessionId: sessionId,
        attachmentId: id,
        extension: extension,
        expectedSizeBytes: source.sizeBytes == 0 ? null : source.sizeBytes,
        contents: source.openRead(),
      );
      final duplicate = await database.query(
        DatabaseConstants.sessionAttachments,
        columns: ['status'],
        where: 'session_id = ? AND sha256 = ?',
        whereArgs: [sessionId, stored.sha256],
        limit: 1,
      );
      if (duplicate.isNotEmpty) {
        final message = duplicate.single['status'] == _pendingDelete
            ? 'يوجد ملف مطابق قيد التنظيف؛ حاول الإضافة مجدداً بعد اكتمال التنظيف.'
            : 'هذا الملف مضاف مسبقاً لهذه الجلسة.';
        throw SessionAttachmentFailure(message);
      }

      final model = SessionAttachmentModel(
        id: id,
        sessionId: sessionId,
        fileName: fileName,
        extension: extension,
        mimeType: _mimeType(extension),
        sizeBytes: stored.sizeBytes,
        sha256: stored.sha256,
        createdAt: _now().toUtc(),
      );
      await database.insert(DatabaseConstants.sessionAttachments, {
        ...model.toMap(),
        'relative_path': stored.relativePath,
      });
      return model;
    } catch (error) {
      if (stored != null) {
        try {
          await fileStore.delete(stored.relativePath);
        } on Object {
          // The next reconciliation removes a file that has no SQLite row.
        }
      }
      if (error is SessionAttachmentFailure) rethrow;
      throw SessionAttachmentFailure(_message(error));
    }
  }

  @override
  Future<SessionAttachment> addDownloaded(
    CloudSessionAttachment remote,
    Uint8List bytes,
  ) {
    final key = (remote.sessionId, remote.sha256);
    final active = _inFlightDownloads[key];
    if (active != null) return active;

    late final Future<SessionAttachment> task;
    task = _withMutationLock(() => _addDownloaded(remote, bytes))
        .whenComplete(() {
          if (identical(_inFlightDownloads[key], task)) {
            _inFlightDownloads.remove(key);
          }
        });
    _inFlightDownloads[key] = task;
    return task;
  }

  Future<SessionAttachment> _addDownloaded(
    CloudSessionAttachment remote,
    Uint8List bytes,
  ) async {
    if (!allowedExtensions.contains(remote.extension) ||
        !RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(remote.id) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(remote.sha256) ||
        remote.sizeBytes < 1 ||
        remote.sizeBytes > maxFileSizeBytes ||
        bytes.length != remote.sizeBytes ||
        crypto.sha256.convert(bytes).toString() != remote.sha256) {
      throw const SessionAttachmentFailure('بيانات الملف السحابي غير صالحة.');
    }
    final session = await database.findById(
      DatabaseConstants.sessions,
      remote.sessionId,
    );
    if (session == null || session['event_id'] != remote.eventId) {
      throw const SessionAttachmentFailure('الجلسة لا تتبع هذه الفعالية.');
    }

    final fileName = _safeDisplayName(remote.fileName);
    if (fileName.isEmpty ||
        p.extension(fileName).replaceFirst('.', '').toLowerCase() !=
            remote.extension) {
      throw const SessionAttachmentFailure('اسم الملف أو امتداده غير صالح.');
    }
    final localId =
        'cloud-${crypto.sha256.convert(utf8.encode('${remote.sessionId}:${remote.sha256}')).toString()}';

    final duplicate = await database.query(
      DatabaseConstants.sessionAttachments,
      columns: ['id', 'status'],
      where: 'session_id = ? AND sha256 = ?',
      whereArgs: [remote.sessionId, remote.sha256],
      limit: 1,
    );
    if (duplicate.isNotEmpty) {
      if (duplicate.single['status'] == _active) {
        final existing = await database.findById(
          DatabaseConstants.sessionAttachments,
          duplicate.single['id']! as String,
        );
        if (existing != null) {
          final existingPath = existing['relative_path']! as String;
          var existingBytesMatch = false;
          try {
            final existingBytes = await fileStore.readBytes(existingPath);
            existingBytesMatch =
                existingBytes.length == remote.sizeBytes &&
                crypto.sha256.convert(existingBytes).toString() ==
                    remote.sha256;
          } on Object {
            // A missing or unreadable local copy is repairable from the
            // authorized cloud object below; metadata alone is not availability.
          }
          if (existingBytesMatch) {
            return SessionAttachmentModel.fromMap(existing, isAvailable: true);
          }

          await fileStore.delete(existingPath);
          final repairedFile = await _storeDownloadedFile(
            remote: remote,
            bytes: bytes,
            localId: localId,
          );
          final repairedModel = SessionAttachmentModel(
            id: existing['id']! as String,
            sessionId: remote.sessionId,
            fileName: fileName,
            extension: remote.extension,
            mimeType: remote.mimeType,
            sizeBytes: repairedFile.sizeBytes,
            sha256: repairedFile.sha256,
            createdAt: remote.uploadedAt.toUtc(),
          );
          try {
            await database.update(
              DatabaseConstants.sessionAttachments,
              {
                ...repairedModel.toMap(),
                'relative_path': repairedFile.relativePath,
              },
              where: 'id = ?',
              whereArgs: [repairedModel.id],
            );
          } catch (error) {
            try {
              await fileStore.delete(repairedFile.relativePath);
            } on Object {
              // Reconciliation removes an orphaned copy after an update failure.
            }
            throw SessionAttachmentFailure(_message(error));
          }
          return repairedModel;
        }
      }
      throw const SessionAttachmentFailure(
        'يوجد ملف مطابق محلياً؛ لم تُكرر نسخة التنزيل.',
      );
    }

    StoredSessionAttachmentFile? stored;
    try {
      stored = await _storeDownloadedFile(
        remote: remote,
        bytes: bytes,
        localId: localId,
      );
      final model = SessionAttachmentModel(
        id: localId,
        sessionId: remote.sessionId,
        fileName: fileName,
        extension: remote.extension,
        mimeType: remote.mimeType,
        sizeBytes: stored.sizeBytes,
        sha256: stored.sha256,
        createdAt: remote.uploadedAt.toUtc(),
      );
      await database.insert(DatabaseConstants.sessionAttachments, {
        ...model.toMap(),
        'relative_path': stored.relativePath,
      });
      return model;
    } catch (error) {
      if (stored != null) {
        try {
          await fileStore.delete(stored.relativePath);
        } on Object {
          // Reconciliation removes bytes with no corresponding SQLite row.
        }
      }
      if (error is SessionAttachmentFailure) rethrow;
      throw SessionAttachmentFailure(_message(error));
    }
  }

  Future<StoredSessionAttachmentFile> _storeDownloadedFile({
    required CloudSessionAttachment remote,
    required Uint8List bytes,
    required String localId,
  }) async {
    final stored = await fileStore.save(
      sessionId: remote.sessionId,
      attachmentId: localId,
      extension: remote.extension,
      expectedSizeBytes: remote.sizeBytes,
      contents: Stream<List<int>>.value(bytes),
    );
    if (stored.sha256 != remote.sha256) {
      try {
        await fileStore.delete(stored.relativePath);
      } on Object {
        // Reconciliation removes any orphaned copy on a later pass.
      }
      throw const SessionAttachmentFailure(
        'لم يطابق الملف المنزّل بصمة SHA-256 المعلنة.',
      );
    }
    return stored;
  }

  @override
  Future<void> open(String attachmentId) async {
    final row = await database.findById(
      DatabaseConstants.sessionAttachments,
      attachmentId,
    );
    if (row == null || row['status'] != _active) {
      throw const SessionAttachmentFailure('المرفق غير موجود.');
    }
    final relativePath = row['relative_path']! as String;
    try {
      final bytes = await fileStore.readBytes(relativePath);
      final digest = crypto.sha256.convert(bytes).toString();
      if (bytes.length != row['size_bytes'] || digest != row['sha256']) {
        throw const SessionAttachmentFailure(
          'النسخة المحلية غير مكتملة أو تالفة؛ أعد تنزيلها أو استورد الملف مجدداً.',
        );
      }
      await fileStore.open(relativePath);
    } on SessionAttachmentFailure {
      rethrow;
    } on Object catch (error) {
      throw SessionAttachmentFailure(_message(error));
    }
  }

  @override
  Future<void> delete(String attachmentId) =>
      _withMutationLock(() => _delete(attachmentId));

  Future<void> _delete(String attachmentId) async {
    final row = await database.findById(
      DatabaseConstants.sessionAttachments,
      attachmentId,
    );
    if (row == null) return;
    await database.update(
      DatabaseConstants.sessionAttachments,
      {'status': _pendingDelete},
      where: 'id = ? AND status = ?',
      whereArgs: [attachmentId, _active],
    );
    await _finishPendingDelete(row);
  }

  Future<void> reconcileOrphanFiles() =>
      _withMutationLock(_reconcileOrphanFiles);

  Future<void> _reconcileOrphanFiles() async {
    final pending = await database.query(
      DatabaseConstants.sessionAttachments,
      where: 'status = ?',
      whereArgs: [_pendingDelete],
    );
    for (final row in pending) {
      try {
        await _finishPendingDelete(row);
      } on Object {
        // Keep the pending record so the next open can retry safely.
      }
    }
    final referencedRows = await database.query(
      DatabaseConstants.sessionAttachments,
      columns: ['relative_path'],
    );
    await fileStore.removeUnreferenced(
      referencedRows.map((row) => row['relative_path']! as String).toSet(),
    );
  }

  Future<void> _finishPendingDelete(Map<String, Object?> row) async {
    final id = row['id']! as String;
    final relativePath = row['relative_path']! as String;
    try {
      await fileStore.delete(relativePath);
      await database.delete(
        DatabaseConstants.sessionAttachments,
        where: 'id = ? AND status = ?',
        whereArgs: [id, _pendingDelete],
      );
    } on Object {
      throw const SessionAttachmentFailure(
        'تعذر تنظيف الملف الآن؛ ستتم إعادة المحاولة عند فتح قائمة المواد.',
      );
    }
  }

  Future<T> _withMutationLock<T>(Future<T> Function() operation) async {
    final previous = _mutationTail;
    final release = Completer<void>();
    _mutationTail = release.future;
    await previous;
    try {
      return await operation();
    } finally {
      release.complete();
    }
  }

  static String _safeDisplayName(String value) {
    final basename = p.basename(value.replaceAll('\\', '/'));
    final withoutControls = basename
        .replaceAll(RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]'), '')
        .trim();
    return String.fromCharCodes(withoutControls.runes.take(240));
  }

  static String _mimeType(String extension) => switch (extension) {
    'pdf' => 'application/pdf',
    'ppt' => 'application/vnd.ms-powerpoint',
    'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    _ => 'application/octet-stream',
  };

  static String _message(Object error) {
    if (error is FileSystemException && error.message.isNotEmpty) {
      return error.message;
    }
    return error
        .toString()
        .replaceFirst('Bad state: ', '')
        .replaceFirst('SessionAttachmentFailure: ', '')
        .replaceFirst('Invalid argument(s): ', '');
  }

  static String _randomId() {
    final random = Random.secure();
    return List.generate(
      4,
      (_) => random.nextInt(0x100000000).toRadixString(16).padLeft(8, '0'),
    ).join();
  }
}
