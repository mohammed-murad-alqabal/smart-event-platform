import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../domain/entities/session.dart';
import '../../domain/repositories/program_repository.dart';
import '../models/session_model.dart';

final class SessionRepositoryImpl implements ProgramRepository {
  const SessionRepositoryImpl(this.database);
  final LocalDatabase database;

  @override
  Future<List<Session>> listByEvent(String eventId) async {
    final rows = await database.query(
      DatabaseConstants.sessions,
      where: 'event_id = ?',
      whereArgs: [eventId],
      orderBy: 'starts_at ASC',
    );
    return rows.map(SessionModel.fromMap).toList();
  }

  @override
  Future<Session?> findById(String id) async {
    final row = await database.findById(DatabaseConstants.sessions, id);
    return row == null ? null : SessionModel.fromMap(row);
  }

  @override
  Future<void> save(Session session) async {
    await database.insert(
      DatabaseConstants.sessions,
      SessionModel.fromEntity(session).toMap(),
    );
  }

  @override
  Future<void> delete(String id) async {
    await database.delete(
      DatabaseConstants.sessions,
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
