import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/core/database/local_database.dart';
import '../../../lib/features/auth/domain/entities/user.dart';
import '../../../lib/features/organizer/domain/organizer_management_service.dart';
import '../../../lib/features/organizer/domain/organizer_report_service.dart';
import '../../../lib/features/reports/domain/local_reports_service.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('يعالج 500 مشاركاً و50 جلسة باستدعاءات قاعدة بيانات محدودة', () async {
    final rawDatabase = await openTestDatabase();
    const organizerId = 'scale-organizer';
    const eventId = 'scale-event';
    const participantCount = 500;
    const sessionCount = 50;
    const sessionsPerParticipant = 10;
    final organizer = User(
      id: organizerId,
      name: 'منظم القياس',
      email: '$organizerId@example.test',
      role: 'organizer',
      createdAt: DateTime.utc(2026, 1, 1),
    );

    await rawDatabase.transaction((tx) async {
      await tx.insert(
        DatabaseConstants.users,
        userValues(id: organizerId, role: 'organizer'),
      );
      final scaleEvent = eventValues(id: eventId, organizerId: organizerId);
      scaleEvent['capacity'] = participantCount + 50;
      await tx.insert(DatabaseConstants.events, scaleEvent);
      for (var sessionIndex = 0; sessionIndex < sessionCount; sessionIndex++) {
        await tx.insert(DatabaseConstants.sessions, {
          'id': 'session-$sessionIndex',
          'event_id': eventId,
          'room_id': null,
          'speaker_id': null,
          'title': 'جلسة $sessionIndex',
          'description': '',
          'starts_at':
              '2026-05-01T${(9 + sessionIndex ~/ 60).toString().padLeft(2, '0')}:00:00.000Z',
          'ends_at':
              '2026-05-01T${(10 + sessionIndex ~/ 60).toString().padLeft(2, '0')}:00:00.000Z',
          'max_attendees': null,
        });
      }

      for (
        var participantIndex = 0;
        participantIndex < participantCount;
        participantIndex++
      ) {
        final userId = 'scale-user-$participantIndex';
        final registrationId = 'scale-registration-$participantIndex';
        final ticketId = 'scale-ticket-$participantIndex';
        final registeredAt = DateTime.utc(
          2026,
          4,
          1,
        ).add(Duration(seconds: participantIndex));
        await tx.insert(DatabaseConstants.users, userValues(id: userId));
        await tx.insert(DatabaseConstants.registrations, {
          'id': registrationId,
          'event_id': eventId,
          'user_id': userId,
          'created_at': registeredAt.toIso8601String(),
        });
        await tx.insert(DatabaseConstants.tickets, {
          'id': ticketId,
          'registration_id': registrationId,
          'qr_nonce': 'scale-nonce-$participantIndex',
          'issued_at': '2026-04-01T00:00:00.000Z',
          'status': 'used',
        });

        final firstSessionIndex = participantIndex % sessionCount;
        for (var offset = 0; offset < sessionsPerParticipant; offset++) {
          final sessionIndex = (firstSessionIndex + offset) % sessionCount;
          await tx.insert(DatabaseConstants.attendance, {
            'id': 'scale-attendance-$participantIndex-$offset',
            'ticket_id': ticketId,
            'session_id': 'session-$sessionIndex',
            'checked_in_at': '2026-05-01T10:00:00.000Z',
          });
        }
        await tx.insert(DatabaseConstants.sessionRatings, {
          'id': 'scale-rating-$participantIndex',
          'user_id': userId,
          'session_id': 'session-$firstSessionIndex',
          'stars': participantIndex % 5 + 1,
          'rated_at': '2026-05-01T12:00:00.000Z',
        });
      }
    });

    final registrationPlan = await rawDatabase.transaction(
      (tx) => tx.rawQuery(
        'EXPLAIN QUERY PLAN SELECT id FROM registrations '
        'WHERE event_id = ? ORDER BY created_at DESC, id ASC',
        [eventId],
      ),
    );
    final ratingPlan = await rawDatabase.transaction(
      (tx) => tx.rawQuery(
        'EXPLAIN QUERY PLAN SELECT id FROM session_ratings WHERE session_id = ?',
        ['session-0'],
      ),
    );
    expect(
      registrationPlan.map((row) => row['detail'].toString()).join(' '),
      allOf(
        contains('idx_registrations_event_created'),
        isNot(contains('USE TEMP B-TREE')),
      ),
    );
    expect(
      ratingPlan.map((row) => row['detail'].toString()).join(' '),
      contains('idx_session_ratings_session'),
    );

    final countedDatabase = _CountingLocalDatabase(rawDatabase);
    final management = OrganizerManagementService(countedDatabase);
    final reports = OrganizerReportService(management);

    final attendees = await management.listAttendees(
      actor: organizer,
      eventId: eventId,
    );
    expect(attendees, hasLength(participantCount));
    expect(
      attendees.every(
        (item) => item.attendedSessions == sessionsPerParticipant,
      ),
      isTrue,
    );
    expect(attendees.every((item) => item.ticketStatus == 'used'), isTrue);
    expect(countedDatabase.readQueryCount, lessThanOrEqualTo(7));
    expect(countedDatabase.findByIdCount, 0);

    countedDatabase.resetCounts();
    final localReport = await LocalReportsService(countedDatabase)
        .eventReport(actor: organizer, eventId: eventId);
    expect(localReport.sessionCount, sessionCount);
    expect(localReport.registrationCount, participantCount);
    expect(localReport.attendedParticipantCount, participantCount);
    expect(
      localReport.attendanceCheckInCount,
      participantCount * sessionsPerParticipant,
    );
    expect(localReport.ratingCount, participantCount);
    expect(localReport.averageRating, 3);
    expect(countedDatabase.readQueryCount, lessThanOrEqualTo(7));
    expect(countedDatabase.findByIdCount, 1);

    countedDatabase.resetCounts();
    final eventReport = await reports.eventReport(
      actor: organizer,
      eventId: eventId,
    );
    expect(eventReport.sessionCount, sessionCount);
    expect(eventReport.registrationCount, participantCount);
    expect(eventReport.attendedParticipantCount, participantCount);
    expect(
      eventReport.attendanceCheckInCount,
      participantCount * sessionsPerParticipant,
    );
    expect(eventReport.ratingCount, participantCount);
    expect(eventReport.ratingDistribution, {
      1: 100,
      2: 100,
      3: 100,
      4: 100,
      5: 100,
    });
    expect(eventReport.averageRating, 3);
    expect(eventReport.sessionMetrics, hasLength(sessionCount));
    expect(
      eventReport.sessionMetrics.every((item) => item.uniqueAttendees == 100),
      isTrue,
    );
    expect(
      eventReport.sessionMetrics.every((item) => item.checkInCount == 100),
      isTrue,
    );
    expect(countedDatabase.readQueryCount, lessThanOrEqualTo(15));
    expect(countedDatabase.findByIdCount, 0);

    countedDatabase.resetCounts();
    final summary = await reports.operationalSummary(
      actor: organizer,
      now: DateTime.utc(2026, 1, 1),
    );
    expect(summary.totalRegistrations, participantCount);
    expect(summary.totalUniqueParticipants, participantCount);
    expect(summary.totalCheckIns, participantCount * sessionsPerParticipant);
    expect(summary.ratingCount, participantCount);
    expect(summary.ticketStatusCounts['used'], participantCount);
    expect(countedDatabase.readQueryCount, lessThanOrEqualTo(12));
    expect(countedDatabase.findByIdCount, 0);

    countedDatabase.resetCounts();
    final attendanceLog = await management.listAttendanceLog(
      actor: organizer,
      eventId: eventId,
    );
    expect(attendanceLog, hasLength(participantCount * sessionsPerParticipant));
    expect(attendanceLog.every((record) => record.eventId == eventId), isTrue);
    expect(countedDatabase.readQueryCount, lessThanOrEqualTo(7));
    expect(countedDatabase.findByIdCount, 0);
  }, timeout: const Timeout(Duration(minutes: 2)));
}

final class _CountingLocalDatabase implements LocalDatabase {
  _CountingLocalDatabase(this._delegate);

  final LocalDatabase _delegate;
  int readQueryCount = 0;
  int findByIdCount = 0;

  void resetCounts() {
    readQueryCount = 0;
    findByIdCount = 0;
  }

  @override
  Future<void> open() => _delegate.open();

  @override
  Future<void> close() => _delegate.close();

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    ConflictAlgorithm conflictAlgorithm = ConflictAlgorithm.abort,
  }) => _delegate.insert(table, values, conflictAlgorithm: conflictAlgorithm);

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    required String where,
    required List<Object?> whereArgs,
  }) => _delegate.update(table, values, where: where, whereArgs: whereArgs);

  @override
  Future<int> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  }) => _delegate.delete(table, where: where, whereArgs: whereArgs);

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
    int? offset,
  }) {
    readQueryCount++;
    return _delegate.query(
      table,
      columns: columns,
      where: where,
      whereArgs: whereArgs,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
  }

  @override
  Future<Map<String, Object?>?> findById(String table, String id) {
    findByIdCount++;
    return _delegate.findById(table, id);
  }

  @override
  Future<T> transaction<T>(Future<T> Function(Transaction tx) action) =>
      _delegate.transaction(action);
}
