import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../domain/entities/attendance.dart';
import '../../domain/repositories/attendance_repository.dart';
import '../models/attendance_model.dart';

final class AttendanceRepositoryImpl implements AttendanceRepository {
  const AttendanceRepositoryImpl(this.database);
  final LocalDatabase database;

  @override
  Future<List<Attendance>> listBySession(String sessionId) async {
    final rows = await database.query(
      DatabaseConstants.attendance,
      where: 'session_id = ?',
      whereArgs: [sessionId],
      orderBy: 'checked_in_at ASC',
    );
    return rows.map(AttendanceModel.fromMap).toList();
  }

  @override
  Future<Attendance?> findForTicket(String ticketId, String sessionId) async {
    final rows = await database.query(
      DatabaseConstants.attendance,
      where: 'ticket_id = ? AND session_id = ?',
      whereArgs: [ticketId, sessionId],
      limit: 1,
    );
    return rows.isEmpty ? null : AttendanceModel.fromMap(rows.first);
  }

  @override
  Future<void> checkIn(Attendance attendance) async {
    final existing = await findForTicket(
      attendance.ticketId,
      attendance.sessionId,
    );
    if (existing != null) return;
    await database.insert(
      DatabaseConstants.attendance,
      AttendanceModel.fromEntity(attendance).toMap(),
    );
  }
}
