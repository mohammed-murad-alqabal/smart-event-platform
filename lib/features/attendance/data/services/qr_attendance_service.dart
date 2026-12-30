import 'dart:convert';

import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../../auth/domain/entities/user.dart';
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
        if (value is Map && value['nonce'] is String) {
          return _fromNonce(value['nonce'] as String);
        }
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
    required this.eventId,
    required this.eventTitle,
    required this.sessionTitle,
    required this.ticketId,
    required this.checkedInAt,
  });
  final String userName;
  final String eventId;
  final String eventTitle;
  final String sessionTitle;
  final String ticketId;
  final DateTime checkedInAt;
}

final class QrCheckInPreview {
  const QrCheckInPreview({
    required this.userName,
    required this.eventId,
    required this.eventTitle,
    required this.sessionTitle,
    required this.ticketId,
  });

  final String userName;
  final String eventId;
  final String eventTitle;
  final String sessionTitle;
  final String ticketId;
}

/// يتحقق من QR ويكتب الحضور داخل SQLite فقط؛ لا يعتمد على الشبكة.
final class QrAttendanceService {
  QrAttendanceService(this.database, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final LocalDatabase database;
  final DateTime Function() _now;

  Future<QrCheckInResult> checkIn({
    required String rawValue,
    required String sessionId,
    required User actor,
  }) async {
    final payload = TicketQrPayload.parse(rawValue);
    if (payload == null) throw const QrAttendanceFailure('رمز QR غير صالح.');
    if (sessionId.trim().isEmpty) {
      throw const QrAttendanceFailure('اختر جلسة صالحة قبل مسح الرمز.');
    }
    if (actor.id.trim().isEmpty ||
        (actor.role != 'organizer' && actor.role != 'admin')) {
      throw const QrAttendanceFailure('يلزم حساب مدير أو منظم لتسجيل الحضور.');
    }

    return database.transaction((tx) async {
      final actors = await tx.query(
        DatabaseConstants.users,
        where: 'id = ?',
        whereArgs: [actor.id],
        limit: 1,
      );
      if (actors.isEmpty ||
          actors.first['role'] != actor.role ||
          !const {'organizer', 'admin'}.contains(actors.first['role'])) {
        throw const QrAttendanceFailure('حسابك غير مخوّل لتسجيل الحضور.');
      }

      final tickets = await tx.query(
        DatabaseConstants.tickets,
        where: 'qr_nonce = ?',
        whereArgs: [payload.nonce],
        limit: 1,
      );
      if (tickets.isEmpty) {
        throw const QrAttendanceFailure('التذكرة غير موجودة على هذا الجهاز.');
      }
      final ticket = tickets.first;
      if (ticket['status'] != 'issued') {
        throw const QrAttendanceFailure('التذكرة ملغاة أو مستخدمة سابقاً.');
      }
      final registrations = await tx.query(
        DatabaseConstants.registrations,
        where: 'id = ?',
        whereArgs: [ticket['registration_id']],
        limit: 1,
      );
      if (registrations.isEmpty) {
        throw const QrAttendanceFailure('التسجيل المرتبط بالتذكرة غير موجود.');
      }
      final registration = registrations.first;
      final sessions = await tx.query(
        DatabaseConstants.sessions,
        where: 'id = ?',
        whereArgs: [sessionId],
        limit: 1,
      );
      if (sessions.isEmpty) {
        throw const QrAttendanceFailure('الجلسة غير موجودة محلياً.');
      }
      final session = sessions.first;
      final eventId = session['event_id']! as String;
      final events = await tx.query(
        DatabaseConstants.events,
        where: 'id = ?',
        whereArgs: [eventId],
        limit: 1,
      );
      if (events.isEmpty ||
          (actor.role != 'admin' && events.first['organizer_id'] != actor.id)) {
        throw const QrAttendanceFailure(
          'لا تملك صلاحية تسجيل الحضور لهذه الفعالية.',
        );
      }
      if (registration['event_id'] != eventId) {
        throw const QrAttendanceFailure('التذكرة لا تخص هذه الفعالية.');
      }
      if (events.first['status'] != 'active') {
        throw const QrAttendanceFailure(
          'لا يمكن تسجيل الحضور إلا لفعالية نشطة.',
        );
      }
      _ensureEventNotExpired(events.first);
      _ensureSessionTimeWindow(session);
      final qrEnabled =
          ((events.first['qr_enabled'] as num?)?.toInt() ?? 1) != 0;
      if (!qrEnabled) {
        throw const QrAttendanceFailure(
          'تسجيل الحضور عبر QR متوقف لهذه الفعالية.',
        );
      }
      final existing = await tx.query(
        DatabaseConstants.attendance,
        where: 'ticket_id = ? AND session_id = ?',
        whereArgs: [ticket['id'], sessionId],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        throw const QrAttendanceFailure(
          'تم تسجيل حضور هذه التذكرة للجلسة مسبقاً.',
        );
      }
      final users = await tx.query(
        DatabaseConstants.users,
        where: 'id = ?',
        whereArgs: [registration['user_id']],
        limit: 1,
      );
      if (users.isEmpty) {
        throw const QrAttendanceFailure('المشارك المرتبط بالتذكرة غير موجود.');
      }

      final checkedInAt = _now().toUtc();
      final attendanceRecord = AttendanceModel(
        id: 'attendance-${ticket['id']}-$sessionId',
        ticketId: ticket['id']! as String,
        sessionId: sessionId,
        checkedInAt: checkedInAt,
      );
      await tx.insert(DatabaseConstants.attendance, attendanceRecord.toMap());
      return QrCheckInResult(
        userName: users.first['name']! as String,
        eventId: eventId,
        eventTitle: events.first['title']! as String,
        sessionTitle: session['title']! as String,
        ticketId: ticket['id']! as String,
        checkedInAt: checkedInAt,
      );
    });
  }

  /// يقرأ بيانات التذكرة والتحقق منها دون كتابة حضور أو مزامنة.
  /// يجب استدعاء [checkIn] بعد موافقة المدير أو المنظم؛
  /// فهو يعيد التحقق داخل معاملة الكتابة.
  Future<QrCheckInPreview> preview({
    required String rawValue,
    required String sessionId,
    required User actor,
  }) async {
    final payload = TicketQrPayload.parse(rawValue);
    if (payload == null) throw const QrAttendanceFailure('رمز QR غير صالح.');
    if (sessionId.trim().isEmpty) {
      throw const QrAttendanceFailure('اختر جلسة صالحة قبل مسح الرمز.');
    }
    if (actor.id.trim().isEmpty ||
        (actor.role != 'organizer' && actor.role != 'admin')) {
      throw const QrAttendanceFailure('يلزم حساب مدير أو منظم لتسجيل الحضور.');
    }

    return database.transaction((tx) async {
      final actors = await tx.query(
        DatabaseConstants.users,
        where: 'id = ?',
        whereArgs: [actor.id],
        limit: 1,
      );
      if (actors.isEmpty ||
          actors.first['role'] != actor.role ||
          !const {'organizer', 'admin'}.contains(actors.first['role'])) {
        throw const QrAttendanceFailure('حسابك غير مخوّل لتسجيل الحضور.');
      }

      final tickets = await tx.query(
        DatabaseConstants.tickets,
        where: 'qr_nonce = ?',
        whereArgs: [payload.nonce],
        limit: 1,
      );
      if (tickets.isEmpty) {
        throw const QrAttendanceFailure('التذكرة غير موجودة على هذا الجهاز.');
      }
      final ticket = tickets.first;
      if (ticket['status'] != 'issued') {
        throw const QrAttendanceFailure('التذكرة ملغاة أو مستخدمة سابقاً.');
      }

      final registrations = await tx.query(
        DatabaseConstants.registrations,
        where: 'id = ?',
        whereArgs: [ticket['registration_id']],
        limit: 1,
      );
      if (registrations.isEmpty) {
        throw const QrAttendanceFailure('التسجيل المرتبط بالتذكرة غير موجود.');
      }
      final registration = registrations.first;
      final sessions = await tx.query(
        DatabaseConstants.sessions,
        where: 'id = ?',
        whereArgs: [sessionId],
        limit: 1,
      );
      if (sessions.isEmpty) {
        throw const QrAttendanceFailure('الجلسة غير موجودة محلياً.');
      }
      final session = sessions.first;
      final eventId = session['event_id']! as String;
      final events = await tx.query(
        DatabaseConstants.events,
        where: 'id = ?',
        whereArgs: [eventId],
        limit: 1,
      );
      if (events.isEmpty ||
          (actor.role != 'admin' && events.first['organizer_id'] != actor.id)) {
        throw const QrAttendanceFailure(
          'لا تملك صلاحية تسجيل الحضور لهذه الفعالية.',
        );
      }
      final event = events.first;
      if (registration['event_id'] != eventId) {
        throw const QrAttendanceFailure('التذكرة لا تخص هذه الفعالية.');
      }
      if (event['status'] != 'active') {
        throw const QrAttendanceFailure(
          'لا يمكن تسجيل الحضور إلا لفعالية نشطة.',
        );
      }
      _ensureEventNotExpired(event);
      final qrEnabled = ((event['qr_enabled'] as num?)?.toInt() ?? 1) != 0;
      if (!qrEnabled) {
        throw const QrAttendanceFailure(
          'تسجيل الحضور عبر QR متوقف لهذه الفعالية.',
        );
      }
      final existing = await tx.query(
        DatabaseConstants.attendance,
        where: 'ticket_id = ? AND session_id = ?',
        whereArgs: [ticket['id'], sessionId],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        throw const QrAttendanceFailure(
          'تم تسجيل حضور هذه التذكرة للجلسة مسبقاً.',
        );
      }
      final users = await tx.query(
        DatabaseConstants.users,
        where: 'id = ?',
        whereArgs: [registration['user_id']],
        limit: 1,
      );
      if (users.isEmpty) {
        throw const QrAttendanceFailure('المشارك المرتبط بالتذكرة غير موجود.');
      }

      return QrCheckInPreview(
        userName: users.first['name']! as String,
        eventId: eventId,
        eventTitle: event['title']! as String,
        sessionTitle: session['title']! as String,
        ticketId: ticket['id']! as String,
      );
    });
  }

  void _ensureEventNotExpired(Map<String, Object?> event) {
    final rawEnd = event['ends_at'];
    final endsAt = rawEnd is String ? DateTime.tryParse(rawEnd) : null;
    if (endsAt == null) {
      throw const QrAttendanceFailure('تعذر التحقق من تاريخ انتهاء الفعالية.');
    }
    if (!endsAt.isAfter(_now().toUtc())) {
      throw const QrAttendanceFailure('انتهت صلاحية التذكرة لهذه الفعالية.');
    }
  }

  void _ensureSessionTimeWindow(Map<String, Object?> session) {
    final rawStart = session['starts_at'];
    final rawEnd = session['ends_at'];
    final startsAt = rawStart is String ? DateTime.tryParse(rawStart) : null;
    final endsAt = rawEnd is String ? DateTime.tryParse(rawEnd) : null;
    if (startsAt == null || endsAt == null) {
      throw const QrAttendanceFailure('تعذر التحقق من وقت الجلسة.');
    }
    final now = _now().toUtc();
    if (now.isBefore(startsAt)) {
      throw const QrAttendanceFailure('لا يمكن تسجيل الحضور قبل بدء الجلسة.');
    }
    if (now.isAfter(endsAt)) {
      throw const QrAttendanceFailure('انتهت صلاحية تسجيل الحضور لهذه الجلسة.');
    }
  }
}
