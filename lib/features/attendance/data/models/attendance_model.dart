import '../../domain/entities/attendance.dart';

final class AttendanceModel extends Attendance {
  const AttendanceModel({
    required super.id,
    required super.ticketId,
    required super.sessionId,
    required super.checkedInAt,
  });

  factory AttendanceModel.fromMap(Map<String, Object?> map) => AttendanceModel(
    id: map['id']! as String,
    ticketId: map['ticket_id']! as String,
    sessionId: map['session_id']! as String,
    checkedInAt: DateTime.parse(map['checked_in_at']! as String),
  );

  factory AttendanceModel.fromEntity(Attendance value) => AttendanceModel(
    id: value.id,
    ticketId: value.ticketId,
    sessionId: value.sessionId,
    checkedInAt: value.checkedInAt,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'ticket_id': ticketId,
    'session_id': sessionId,
    'checked_in_at': checkedInAt.toIso8601String(),
  };
}
