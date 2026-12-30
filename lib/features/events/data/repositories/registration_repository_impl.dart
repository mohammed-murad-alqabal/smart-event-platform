import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../models/registration_model.dart';

final class RegistrationRepositoryFailure implements Exception {
  const RegistrationRepositoryFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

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

  Future<void> save(RegistrationModel registration) async {
    final event = await database.findById(
      DatabaseConstants.events,
      registration.eventId,
    );
    if (event == null) {
      throw const RegistrationRepositoryFailure('الفعالية غير موجودة محلياً.');
    }
    final user = await database.findById(
      DatabaseConstants.users,
      registration.userId,
    );
    if (user == null) {
      throw const RegistrationRepositoryFailure('المستخدم غير موجود محلياً.');
    }

    final existing = await findForUser(
      registration.eventId,
      registration.userId,
    );
    if (existing != null) {
      throw const RegistrationRepositoryFailure(
        'سبق تسجيل هذا المستخدم في الفعالية.',
      );
    }

    final activeRows = await database.query(
      DatabaseConstants.registrations,
      where: 'event_id = ?',
      whereArgs: [registration.eventId],
    );
    var activeCount = 0;
    for (final row in activeRows) {
      final ticketRows = await database.query(
        DatabaseConstants.tickets,
        where: 'registration_id = ?',
        whereArgs: [row['id']],
        limit: 1,
      );
      if (ticketRows.isEmpty || ticketRows.first['status'] != 'cancelled') {
        activeCount++;
      }
    }
    final capacity = (event['capacity'] as num?)?.toInt() ?? 0;
    if (activeCount >= capacity) {
      throw const RegistrationRepositoryFailure('اكتملت سعة الفعالية.');
    }

    await database.insert(
      DatabaseConstants.registrations,
      registration.toMap(),
    );
  }
}
