import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../models/ticket_model.dart';

final class TicketRepositoryImpl {
  const TicketRepositoryImpl(this.database);
  final LocalDatabase database;

  Future<TicketModel?> findByQrNonce(String nonce) async {
    final rows = await database.query(
      DatabaseConstants.tickets,
      where: 'qr_nonce = ?',
      whereArgs: [nonce],
      limit: 1,
    );
    return rows.isEmpty ? null : TicketModel.fromMap(rows.first);
  }

  Future<TicketModel?> findByRegistration(String registrationId) async {
    final row = await database.query(
      DatabaseConstants.tickets,
      where: 'registration_id = ?',
      whereArgs: [registrationId],
      limit: 1,
    );
    return row.isEmpty ? null : TicketModel.fromMap(row.first);
  }

  Future<void> save(TicketModel ticket) async =>
      database.insert(DatabaseConstants.tickets, ticket.toMap());
  Future<void> markUsed(String id) async => database.update(
    DatabaseConstants.tickets,
    {'status': 'used'},
    where: 'id = ?',
    whereArgs: [id],
  );
}
