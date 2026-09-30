import 'dart:convert';

import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../models/attendance_model.dart';

final class QrAttendanceFailure implements Exception {
  const QrAttendanceFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

final class TicketQrPayload {
  const TicketQrPayload({required this.nonce});
  final String nonce;

  static TicketQrPayload? parse(String? rawValue) {
    final raw = rawValue?.trim();
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('{')) {
      try {
        final value = jsonDecode(raw);
        if (value is Map && value['nonce'] is String)
          return _fromNonce(value['nonce'] as String);
      } on FormatException {
        return null;
      }
    }
    final uri = Uri.tryParse(raw);
    final queryNonce = uri?.queryParameters['nonce'];
    if (queryNonce != null) return _fromNonce(queryNonce);
    return _fromNonce(raw);
  }

  static TicketQrPayload? _fromNonce(String value) {
    final nonce = value.trim();
    if (nonce.length < 8 || nonce.contains(RegExp(r'[\s<>]'))) return null;
    return TicketQrPayload(nonce: nonce);
  }
}

final class QrCheckInResult {
  const QrCheckInResult({
    required this.userName,
    required this.eventTitle,
    required this.sessionTitle,
    required this.ticketId,
    required this.checkedInAt,
  });
  final String userName;
  final String eventTitle;
  final String sessionTitle;
  final String ticketId;
  final DateTime checkedInAt;
}

/// يتحقق من QR ويكتب الحضور داخل SQLite فقط؛ لا يعتمد على الشبكة.
final class QrAttendanceService {
  const QrAttendanceService(this.database);
  final LocalDatabase database;

  Future<QrCheckInResult> checkIn({
    required String rawValue,
    required String sessionId,
    required String organizerId,
  }) async {
    final payload = TicketQrPayload.parse(rawValue);
    if (payload == null) throw const QrAttendanceFailure('رمز QR غير صالح.');
    return database.transaction((tx) async {
      final tickets = await tx.query(
        DatabaseConstants.tickets,
        where: 'qr_nonce = ?',
        whereArgs: [payload.nonce],
        limit: 1,
      );
      if (tickets.isEmpty)
        throw const QrAttendanceFailure('التذكرة غير موجودة على هذا الجهاز.');
      final ticket = tickets.first;
      if (ticket['status'] != 'issued')
        throw const QrAttendanceFailure('التذكرة ملغاة أو مستخدمة سابقاً.');
      final registrations = await tx.query(
        DatabaseConstants.registrations,
        where: 'id = ?',
        whereArgs: [ticket['registration_id']],
        limit: 1,
      );
      if (registrations.isEmpty)
        throw const QrAttendanceFailure('التسجيل المرتبط بالتذكرة غير موجود.');
      final registration = registrations.first;
      final sessions = await tx.query(
        DatabaseConstants.sessions,
        where: 'id = ?',
        whereArgs: [sessionId],
        limit: 1,
      );
      if (sessions.isEmpty)
        throw const QrAttendanceFailure('الجلسة غير موجودة محلياً.');
      final session = sessions.first;
      final events = await tx.query(
        DatabaseConstants.events,
        where: 'id = ?',
        whereArgs: [session['event_id']],
        limit: 1,
      );
      if (events.isEmpty || events.first['organizer_id'] != organizerId)
        throw const QrAttendanceFailure(
          'لا تملك صلاحية تسجيل الحضور لهذه الفعالية.',
        );
      if (registration['event_id'] != session['event_id'])
        throw const QrAttendanceFailure('التذكرة لا تخص هذه الفعالية.');
      if (events.first['status'] == 'archived' ||
          events.first['status'] == 'completed') {
        throw const QrAttendanceFailure(
          'لا يمكن تسجيل الحضور لفعالية منتهية أو مؤرشفة.',
        );
      }
      final existing = await tx.query(
        DatabaseConstants.attendance,
        where: 'ticket_id = ? AND session_id = ?',
        whereArgs: [ticket['id'], sessionId],
        limit: 1,
      );
      if (existing.isNotEmpty)
        throw const QrAttendanceFailure(
          'تم تسجيل حضور هذه التذكرة للجلسة مسبقاً.',
        );
      final users = await tx.query(
        DatabaseConstants.users,
        where: 'id = ?',
        whereArgs: [registration['user_id']],
        limit: 1,
      );
      if (users.isEmpty)
        throw const QrAttendanceFailure('المشارك المرتبط بالتذكرة غير موجود.');
      final checkedInAt = DateTime.now().toUtc();
      await tx.insert(
        DatabaseConstants.attendance,
        AttendanceModel(
          id: 'attendance-${ticket['id']}-$sessionId',
          ticketId: ticket['id']! as String,
          sessionId: sessionId,
          checkedInAt: checkedInAt,
        ).toMap(),
      );
      return QrCheckInResult(
        userName: users.first['name']! as String,
        eventTitle: events.first['title']! as String,
        sessionTitle: session['title']! as String,
        ticketId: ticket['id']! as String,
        checkedInAt: checkedInAt,
      );
    });
  }
}
