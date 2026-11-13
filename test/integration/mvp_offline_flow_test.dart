import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/local_app_data.dart';
import '../../lib/core/database/database_constants.dart';
import '../../lib/features/attendance/data/services/qr_attendance_service.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../../lib/features/reports/domain/entities/local_report.dart';
import '../helpers/database_test_support.dart';

void main() {
  test('ينفذ دورة MVP المحلية كاملة دون اتصال', () async {
    final database = await openTestDatabase();
    var currentTime = DateTime.now().toUtc();
    final data = LocalAppData.testing(database, clock: () => currentTime);
    final eventStart = currentTime.add(const Duration(hours: 1));
    final sessionOneStart = eventStart.add(const Duration(hours: 1));
    final sessionTwoStart = eventStart.add(const Duration(hours: 3));
    final organizer = User(
      id: 'mvp-organizer',
      name: 'منظم MVP',
      email: 'organizer@mvp.test',
      role: 'organizer',
      createdAt: DateTime.utc(2026, 1, 1),
    );
    final participant = User(
      id: 'mvp-participant',
      name: 'مشارك MVP',
      email: 'participant@mvp.test',
      role: 'participant',
      createdAt: DateTime.utc(2026, 1, 1),
    );
    await database.insert(DatabaseConstants.users, {
      'id': organizer.id,
      'name': organizer.name,
      'email': organizer.email,
      'role': organizer.role,
      'created_at': organizer.createdAt.toIso8601String(),
    });
    await database.insert(DatabaseConstants.users, {
      'id': participant.id,
      'name': participant.name,
      'email': participant.email,
      'role': participant.role,
      'created_at': participant.createdAt.toIso8601String(),
    });
    await database.insert(DatabaseConstants.events, {
      'id': 'mvp-event',
      'organizer_id': organizer.id,
      'title': 'فعالية MVP دون اتصال',
      'description': 'اختبار دورة المنتج المحلية كاملة.',
      'starts_at': eventStart.toIso8601String(),
      'ends_at': eventStart.add(const Duration(hours: 8)).toIso8601String(),
      'registration_closes_at': eventStart
          .subtract(const Duration(minutes: 10))
          .toIso8601String(),
      'location': 'مختبر Offline-First',
      'capacity': 25,
      'status': 'active',
      'created_at': currentTime
          .subtract(const Duration(days: 1))
          .toIso8601String(),
    });
    await database.insert(DatabaseConstants.sessions, {
      'id': 'mvp-session-1',
      'event_id': 'mvp-event',
      'title': 'الجلسة الأساسية',
      'description': 'جلسة قابلة للتقييم بعد الحضور.',
      'starts_at': sessionOneStart.toIso8601String(),
      'ends_at': sessionOneStart
          .add(const Duration(hours: 1))
          .toIso8601String(),
    });
    await database.insert(DatabaseConstants.sessions, {
      'id': 'mvp-session-2',
      'event_id': 'mvp-event',
      'title': 'جلسة التوصيات',
      'description': 'جلسة مستقبلية تظهر في التوصيات.',
      'starts_at': sessionTwoStart.toIso8601String(),
      'ends_at': sessionTwoStart
          .add(const Duration(hours: 1))
          .toIso8601String(),
    });

    final ticket = await data.registerForEvent(
      eventId: 'mvp-event',
      userId: participant.id,
    );
    expect(ticket.status, 'issued');
    expect(ticket.qrNonce, isNot(contains('mvp-event')));
    expect(base64Url.decode(ticket.qrNonce), hasLength(32));

    await data.saveSessionForUser(
      userId: participant.id,
      sessionId: 'mvp-session-2',
    );
    expect(
      await data.isSessionSavedForUser(
        userId: participant.id,
        sessionId: 'mvp-session-2',
      ),
      isTrue,
    );

    final checkIn =
        await QrAttendanceService(
          database,
          now: () => sessionOneStart.add(const Duration(minutes: 30)),
        ).checkIn(
          rawValue:
              'smart-event://ticket?nonce=${Uri.encodeComponent(ticket.qrNonce)}',
          sessionId: 'mvp-session-1',
          actor: organizer,
        );
    expect(checkIn.ticketId, ticket.id);
    expect(checkIn.userName, participant.name);

    currentTime = sessionOneStart.add(const Duration(hours: 1, minutes: 5));
    await data.rateSession(
      userId: participant.id,
      sessionId: 'mvp-session-1',
      stars: 5,
    );
    expect(
      await data.ratings.findForUser(participant.id, 'mvp-session-1'),
      isNotNull,
    );

    final recommendations = await data.recommendationsForUser(participant.id);
    expect(
      recommendations.map((session) => session.id),
      contains('mvp-session-2'),
    );
    expect(
      recommendations.map((session) => session.id),
      isNot(contains('mvp-session-1')),
    );

    final report = await data.localReports.eventReport(
      actor: organizer,
      eventId: 'mvp-event',
      filter: const ReportFilter(),
    );
    expect(report.registrationCount, 1);
    expect(report.attendedParticipantCount, 1);
    expect(report.attendanceCheckInCount, 1);
    expect(report.ratingCount, 1);
    expect(report.averageRating, 5);

    final offlineSnapshot = await data.syncManager.synchronize(
      ownerUid: participant.id,
    );
    expect(offlineSnapshot.availability.name, 'failed');
    expect(offlineSnapshot.pendingCount, greaterThan(0));
    expect(await data.currentTicket(participant.id), isNotNull);
    expect(await database.query(DatabaseConstants.attendance), hasLength(1));
    expect(
      (await data.recommendationsForUser(participant.id))
          .map((session) => session.id),
      contains('mvp-session-2'),
    );
  });
}
