import '../entities/attendance.dart';

abstract interface class AttendanceRepository {
  Future<List<Attendance>> listBySession(String sessionId);
  Future<Attendance?> findForTicket(String ticketId, String sessionId);
  Future<void> checkIn(Attendance attendance);
}
