import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../models/ticket_model.dart';

final class TicketRepositoryFailure implements Exception {
  const TicketRepositoryFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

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

  Future<void> save(TicketModel ticket) async {
    if (ticket.qrNonce.trim().isEmpty) {
      throw const TicketRepositoryFailure('رمز QR للتذكرة مطلوب.');
    }
    final registration = await database.findById(
      DatabaseConstants.registrations,
      ticket.registrationId,
    );
    if (registration == null) {
      throw const TicketRepositoryFailure(
        'التسجيل المرتبط بالتذكرة غير موجود.',
      );
    }
    await database.insert(DatabaseConstants.tickets, ticket.toMap());
  }

  Future<void> markUsed(String id) async {
    final row = await database.findById(DatabaseConstants.tickets, id);
    if (row == null) {
      throw const TicketRepositoryFailure('التذكرة غير موجودة.');
    }
    if (row['status'] == 'used') return;
    if (row['status'] != 'issued') {
      throw const TicketRepositoryFailure(
        'لا يمكن استخدام تذكرة ملغاة أو غير صادرة.',
      );
    }
    final changed = await database.update(
      DatabaseConstants.tickets,
      {'status': 'used'},
      where: 'id = ? AND status = ?',
      whereArgs: [id, 'issued'],
    );
    if (changed == 0) {
      throw const TicketRepositoryFailure('تعذر تحديث حالة التذكرة بشكل ذري.');
    }
  }

  Future<void> markCancelled(String id) async {
    final row = await database.findById(DatabaseConstants.tickets, id);
    if (row == null) {
      throw const TicketRepositoryFailure('التذكرة غير موجودة.');
    }
    if (row['status'] == 'cancelled') return;
    if (row['status'] == 'used') {
      throw const TicketRepositoryFailure(
        'لا يمكن إلغاء تذكرة استُخدمت للحضور.',
      );
    }
    final changed = await database.update(
      DatabaseConstants.tickets,
      {'status': 'cancelled'},
      where: 'id = ? AND status = ?',
      whereArgs: [id, 'issued'],
    );
    if (changed == 0) {
      throw const TicketRepositoryFailure('تعذر إلغاء التذكرة بشكل ذري.');
    }
  }
}
