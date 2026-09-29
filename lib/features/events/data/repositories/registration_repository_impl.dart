import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../models/registration_model.dart';

final class RegistrationRepositoryImpl {
  const RegistrationRepositoryImpl(this.database);
  final LocalDatabase database;

  Future<RegistrationModel?> findForUser(String eventId, String userId) async {
    final rows = await database.query(
      DatabaseConstants.registrations,
      where: 'event_id = ? AND user_id = ?',
      whereArgs: [eventId, userId],
      limit: 1,
    );
    return rows.isEmpty ? null : RegistrationModel.fromMap(rows.first);
  }

  Future<void> save(RegistrationModel registration) async =>
      database.insert(DatabaseConstants.registrations, registration.toMap());
}
