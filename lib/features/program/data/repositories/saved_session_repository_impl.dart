import 'package:sqflite/sqflite.dart';

import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../domain/entities/saved_session.dart';
import '../../domain/repositories/saved_session_repository.dart';
import '../models/saved_session_model.dart';

final class SavedSessionRepositoryImpl implements SavedSessionRepository {
  const SavedSessionRepositoryImpl(this.database);
  final LocalDatabase database;

  @override
  Future<List<SavedSession>> listForUser(String userId) async {
    final rows = await database.query(
      DatabaseConstants.savedSessions,
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'saved_at DESC',
    );
    return rows.map(SavedSessionModel.fromMap).toList();
  }

  @override
  Future<SavedSession?> find(String userId, String sessionId) async {
    final rows = await database.query(
      DatabaseConstants.savedSessions,
      where: 'user_id = ? AND session_id = ?',
      whereArgs: [userId, sessionId],
      limit: 1,
    );
    return rows.isEmpty ? null : SavedSessionModel.fromMap(rows.first);
  }

  @override
  Future<bool> isSaved(String userId, String sessionId) async =>
      (await find(userId, sessionId)) != null;

  @override
  Future<void> save(SavedSession savedSession) async {
    await database.insert(
      DatabaseConstants.savedSessions,
      SavedSessionModel.fromEntity(savedSession).toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  @override
  Future<void> delete(String userId, String sessionId) async {
    await database.delete(
      DatabaseConstants.savedSessions,
      where: 'user_id = ? AND session_id = ?',
      whereArgs: [userId, sessionId],
    );
  }
}
