import '../../../core/database/database_constants.dart';
import '../../../core/database/local_database.dart';
import '../../auth/domain/entities/user.dart';
import '../../events/data/models/event_model.dart';
import '../../events/domain/entities/event.dart';
import 'entities/local_report.dart';

class LocalReportsFailure implements Exception {
  const LocalReportsFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// يجمع التقارير من SQLite فقط، مع فرض نطاق الملكية للمنظم.
final class LocalReportsService {
  const LocalReportsService(this.database);
  final LocalDatabase database;

  Future<LocalEventReport> eventReport({
    required User actor,
    required String eventId,
    ReportFilter filter = const ReportFilter(),
  }) async {
    _requireReportsRole(actor);
    final event = await _findScopedEvent(actor, eventId);
    if (event == null) {
      throw const LocalReportsFailure('لا تملك صلاحية إنشاء تقرير لهذه الفعالية.');
    }
    final sessions = await database.query(
      DatabaseConstants.sessions,
      where: 'event_id = ?',
      whereArgs: [event.id],
    );
    final sessionIds = sessions.map((row) => row['id']! as String).toSet();
    final ratings = await _ratingsForSessions(sessionIds);
    final attendees = <ReportAttendee>[];
    final registrations = await database.query(
      DatabaseConstants.registrations,
      where: 'event_id = ?',
      whereArgs: [event.id],
      orderBy: 'created_at ASC',
    );
    for (final registration in registrations) {
      final registeredAt = DateTime.parse(registration['created_at']! as String);
      if (filter.from != null && registeredAt.isBefore(filter.from!)) continue;
      if (filter.to != null && !registeredAt.isBefore(filter.to!)) continue;
      final ticketRows = await database.query(
        DatabaseConstants.tickets,
        where: 'registration_id = ?',
        whereArgs: [registration['id']],
        limit: 1,
      );
      final ticketStatus = ticketRows.isEmpty ? 'missing' : ticketRows.first['status']! as String;
      if (filter.status != 'all' && ticketStatus != filter.status) continue;
      final user = await database.findById(DatabaseConstants.users, registration['user_id']! as String);
      if (user == null) continue;
      var attendedSessions = 0;
      if (ticketRows.isNotEmpty) {
        final attendance = await database.query(
          DatabaseConstants.attendance,
          where: 'ticket_id = ?',
          whereArgs: [ticketRows.first['id']],
        );
        attendedSessions = attendance.where((row) => sessionIds.contains(row['session_id'])).length;
      }
      attendees.add(ReportAttendee(
        name: user['name']! as String,
        email: user['email']! as String,
        eventTitle: event.title,
        registeredAt: registeredAt,
        ticketStatus: ticketStatus,
        attendedSessions: attendedSessions,
      ));
    }
    final ratingValues = ratings.values.toList();
    return LocalEventReport(
      eventId: event.id,
      eventTitle: event.title,
      status: event.status,
      startsAt: event.startsAt,
      capacity: event.capacity,
      sessionCount: sessions.length,
      registrationCount: attendees.length,
      attendedParticipantCount: attendees.where((item) => item.attended).length,
      attendanceCheckInCount: attendees.fold(0, (sum, item) => sum + item.attendedSessions),
      averageRating: ratingValues.isEmpty ? 0 : ratingValues.reduce((a, b) => a + b) / ratingValues.length,
      ratingCount: ratingValues.length,
      attendees: attendees,
    );
  }

  Future<List<Event>> accessibleEvents({required User actor}) async {
    _requireReportsRole(actor);
    final rows = await database.query(
      DatabaseConstants.events,
      where: actor.role == 'organizer' ? 'organizer_id = ?' : null,
      whereArgs: actor.role == 'organizer' ? [actor.id] : null,
      orderBy: 'starts_at ASC',
    );
    return rows.map(EventModel.fromMap).toList();
  }

  Future<LocalReportsSummary> summary({
    required User actor,
    ReportFilter filter = const ReportFilter(),
  }) async {
    final events = await accessibleEvents(actor: actor);
    final selected = filter.eventId == null
        ? events
        : events.where((event) => event.id == filter.eventId).toList();
    final rows = <ReportEventRow>[];
    for (final event in selected) {
      final report = await eventReport(actor: actor, eventId: event.id, filter: filter);
      rows.add(ReportEventRow(
        eventId: event.id,
        title: event.title,
        status: event.status,
        startsAt: event.startsAt,
        capacity: event.capacity,
        registrations: report.registrationCount,
        attendedParticipants: report.attendedParticipantCount,
        checkIns: report.attendanceCheckInCount,
      ));
    }
    return LocalReportsSummary(events: rows, generatedAt: DateTime.now().toUtc());
  }

  Future<Map<String, double>> _ratingsForSessions(Set<String> sessionIds) async {
    final values = <String, double>{};
    for (final sessionId in sessionIds) {
      final rows = await database.query(
        DatabaseConstants.sessionRatings,
        where: 'session_id = ?',
        whereArgs: [sessionId],
      );
      for (final row in rows) {
        values['${sessionId}-${row['id']}'] = (row['stars']! as int).toDouble();
      }
    }
    return values;
  }

  Future<Event?> _findScopedEvent(User actor, String eventId) async {
    final row = await database.findById(DatabaseConstants.events, eventId);
    if (row == null) return null;
    if (actor.role == 'organizer' && row['organizer_id'] != actor.id) return null;
    return EventModel.fromMap(row);
  }

  void _requireReportsRole(User actor) {
    if (actor.role != 'admin' && actor.role != 'organizer') {
      throw const LocalReportsFailure('التقارير متاحة للمدير والمنظم فقط.');
    }
  }
}
