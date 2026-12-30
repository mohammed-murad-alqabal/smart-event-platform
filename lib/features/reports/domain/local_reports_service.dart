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
    await _requireReportsRole(actor);
    final event = await _findScopedEvent(actor, eventId);
    if (event == null) {
      throw const LocalReportsFailure(
        'لا تملك صلاحية إنشاء تقرير لهذه الفعالية.',
      );
    }
    final sessions = await database.query(
      DatabaseConstants.sessions,
      columns: const ['id'],
      where: 'event_id = ?',
      whereArgs: [event.id],
    );
    final sessionIds = sessions.map((row) => row['id']! as String).toSet();
    final ratings = await _ratingsForSessions(sessionIds);
    final registrations = await database.query(
      DatabaseConstants.registrations,
      columns: const ['id', 'user_id', 'created_at'],
      where: 'event_id = ?',
      whereArgs: [event.id],
      orderBy: 'created_at ASC, id ASC',
    );
    final tickets = await _queryForIds(
      DatabaseConstants.tickets,
      'registration_id',
      registrations.map((row) => row['id']! as String),
      columns: const ['id', 'registration_id', 'status'],
    );
    final ticketByRegistrationId = {
      for (final ticket in tickets)
        ticket['registration_id']! as String: ticket,
    };
    final selectedRegistrations = <Map<String, Object?>>[];
    for (final registration in registrations) {
      final registeredAt = DateTime.parse(
        registration['created_at']! as String,
      );
      if (filter.from != null && registeredAt.isBefore(filter.from!)) continue;
      if (filter.to != null && !registeredAt.isBefore(filter.to!)) continue;
      final ticket = ticketByRegistrationId[registration['id']! as String];
      final ticketStatus = ticket == null
          ? 'missing'
          : ticket['status']! as String;
      if (filter.status != 'all' && ticketStatus != filter.status) continue;
      selectedRegistrations.add(registration);
    }

    final users = await _queryForIds(
      DatabaseConstants.users,
      'id',
      selectedRegistrations.map((row) => row['user_id']! as String),
      columns: const ['id', 'name', 'email'],
    );
    final usersById = {for (final user in users) user['id']! as String: user};
    final selectedTickets = selectedRegistrations
        .map((row) => ticketByRegistrationId[row['id']! as String])
        .whereType<Map<String, Object?>>();
    final attendanceRows = sessionIds.isEmpty
        ? const <Map<String, Object?>>[]
        : await _queryForIds(
            DatabaseConstants.attendance,
            'ticket_id',
            selectedTickets.map((ticket) => ticket['id']! as String),
            columns: const ['ticket_id', 'session_id'],
          );
    final attendanceByTicketId = <String, int>{};
    for (final attendance in attendanceRows) {
      if (!sessionIds.contains(attendance['session_id']! as String)) continue;
      final ticketId = attendance['ticket_id']! as String;
      attendanceByTicketId[ticketId] =
          (attendanceByTicketId[ticketId] ?? 0) + 1;
    }

    final attendees = <ReportAttendee>[];
    for (final registration in selectedRegistrations) {
      final user = usersById[registration['user_id']! as String];
      if (user == null) continue;
      final ticket = ticketByRegistrationId[registration['id']! as String];
      final ticketId = ticket?['id'] as String?;
      final registeredAt = DateTime.parse(
        registration['created_at']! as String,
      );
      attendees.add(
        ReportAttendee(
          name: user['name']! as String,
          email: user['email']! as String,
          eventTitle: event.title,
          registeredAt: registeredAt,
          ticketStatus: ticket == null
              ? 'missing'
              : ticket['status']! as String,
          attendedSessions: ticketId == null
              ? 0
              : attendanceByTicketId[ticketId] ?? 0,
        ),
      );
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
      attendanceCheckInCount: attendees.fold(
        0,
        (sum, item) => sum + item.attendedSessions,
      ),
      averageRating: ratingValues.isEmpty
          ? 0
          : ratingValues.reduce((a, b) => a + b) / ratingValues.length,
      ratingCount: ratingValues.length,
      attendees: attendees,
    );
  }

  Future<List<Event>> accessibleEvents({required User actor}) async {
    await _requireReportsRole(actor);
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
      final report = await eventReport(
        actor: actor,
        eventId: event.id,
        filter: filter,
      );
      rows.add(
        ReportEventRow(
          eventId: event.id,
          title: event.title,
          status: event.status,
          startsAt: event.startsAt,
          capacity: event.capacity,
          registrations: report.registrationCount,
          attendedParticipants: report.attendedParticipantCount,
          checkIns: report.attendanceCheckInCount,
        ),
      );
    }
    return LocalReportsSummary(
      events: rows,
      generatedAt: DateTime.now().toUtc(),
    );
  }

  Future<Map<String, double>> _ratingsForSessions(
    Set<String> sessionIds,
  ) async {
    final values = <String, double>{};
    final rows = await _queryForIds(
      DatabaseConstants.sessionRatings,
      'session_id',
      sessionIds,
      columns: const ['id', 'session_id', 'stars'],
    );
    for (final row in rows) {
      values['${row['session_id']}-${row['id']}'] = (row['stars']! as int)
          .toDouble();
    }
    return values;
  }

  Future<List<Map<String, Object?>>> _queryForIds(
    String table,
    String column,
    Iterable<String> ids, {
    List<String>? columns,
  }) async {
    final orderedIds = ids.toSet().toList(growable: false);
    final rows = <Map<String, Object?>>[];
    for (var offset = 0; offset < orderedIds.length; offset += 900) {
      final batch = orderedIds.skip(offset).take(900).toList(growable: false);
      rows.addAll(
        await database.query(
          table,
          columns: columns,
          where: '$column IN (${List.filled(batch.length, '?').join(', ')})',
          whereArgs: batch,
        ),
      );
    }
    return rows;
  }

  Future<Event?> _findScopedEvent(User actor, String eventId) async {
    final row = await database.findById(DatabaseConstants.events, eventId);
    if (row == null) return null;
    if (actor.role == 'organizer' && row['organizer_id'] != actor.id)
      return null;
    return EventModel.fromMap(row);
  }

  Future<void> _requireReportsRole(User actor) async {
    if (actor.role != 'admin' && actor.role != 'organizer') {
      throw const LocalReportsFailure('التقارير متاحة للمدير والمنظم فقط.');
    }
    await database.transaction((tx) async {
      final persisted = await tx.query(
        DatabaseConstants.users,
        columns: const ['id', 'role'],
        where: 'id = ?',
        whereArgs: [actor.id],
        limit: 1,
      );
      if (persisted.isEmpty ||
          persisted.first['role'] != actor.role ||
          !const {'admin', 'organizer'}.contains(persisted.first['role'])) {
        throw const LocalReportsFailure(
          'حسابك غير موجود أو لم تعد صلاحية عرض التقارير صالحة.',
        );
      }
    });
  }
}
