import '../entities/session.dart';

abstract interface class ProgramRepository {
  Future<List<Session>> listByEvent(String eventId);
  Future<Session?> findById(String id);
  Future<void> save(Session session);
  Future<void> update(Session session);
  Future<void> delete(String id);
}
