import '../entities/session_attachment.dart';

abstract interface class SessionAttachmentRepository {
  Future<List<SessionAttachment>> listForSession(String sessionId);

  /// Returns null if the user closes the native picker without selecting a file.
  Future<SessionAttachment?> addFromPicker(String sessionId);

  Future<void> open(String attachmentId);

  Future<void> delete(String attachmentId);

  /// Retries pending deletes and removes files not referenced by SQLite.
  Future<void> reconcileOrphanFiles();
}
