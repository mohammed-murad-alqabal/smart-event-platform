import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../models/session_rating_model.dart';

final class SessionRatingRepositoryImpl {
  const SessionRatingRepositoryImpl(this.database);
  final LocalDatabase database;

  Future<SessionRatingModel?> findForUser(
    String userId,
    String sessionId,
  ) async {
    final rows = await database.query(
      DatabaseConstants.sessionRatings,
      where: 'user_id = ? AND session_id = ?',
      whereArgs: [userId, sessionId],
      limit: 1,
    );
    return rows.isEmpty ? null : SessionRatingModel.fromMap(rows.first);
  }

  Future<void> save(SessionRatingModel rating) async =>
      database.insert(DatabaseConstants.sessionRatings, rating.toMap());
}
