import 'dart:typed_data';

import '../entities/cloud_session_attachment.dart';
import '../entities/session_attachment.dart';

abstract interface class SessionAttachmentRepository {
  Future<List<SessionAttachment>> listForSession(String sessionId);

  /// Returns null if the user closes the native picker without selecting a file.
  Future<SessionAttachment?> addFromPicker(String sessionId);

  /// Validates and stores a cloud file in the same local-only file store.
  Future<SessionAttachment> addDownloaded(
    CloudSessionAttachment remote,
    Uint8List bytes,
  );

  Future<void> open(String attachmentId);

  Future<void> delete(String attachmentId);

  /// Retries pending deletes and removes files not referenced by SQLite.
  Future<void> reconcileOrphanFiles();
}
