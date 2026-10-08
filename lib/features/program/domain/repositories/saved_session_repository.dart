import '../entities/saved_session.dart';

abstract interface class SavedSessionRepository {
  Future<List<SavedSession>> listForUser(String userId);
  Future<SavedSession?> find(String userId, String sessionId);
  Future<bool> isSaved(String userId, String sessionId);
  Future<void> save(SavedSession savedSession);
  Future<void> delete(String userId, String sessionId);
}
