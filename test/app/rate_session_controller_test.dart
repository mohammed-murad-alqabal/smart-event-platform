import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/local_app_data.dart';
import '../../lib/core/database/database_constants.dart';
import '../../lib/core/database/sqflite_local_database.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../../lib/features/organizer/domain/organizer_report_service.dart';
import '../../lib/features/ratings/domain/session_rating_failure.dart';
import '../helpers/database_test_support.dart';

void main() {
  test('تستبعد جلسة بدأت من التوصيات وتحدث ملخص التقييم المحلي', () async {
    final fixture = await _ratingFixture();
    final query = ReportQuery(eventId: 'event-1');
    final reportProvider = localEventReportProvider(query);
    final organizerFilter = OrganizerReportFilter(eventId: 'event-1');
    final organizerReportProvider = organizerEventReportProvider(
      organizerFilter,
    );
    var reportBuildCount = 0;
    var organizerReportBuildCount = 0;
    var operationalSummaryBuildCount = 0;
    final participant = _user('participant-1', 'participant');
    final organizer = _user('organizer-1', 'organizer');
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWith((ref) async => participant),
        localAppDataProvider.overrideWith((ref) async => fixture.data),
        reportProvider.overrideWith((ref) async {
          reportBuildCount++;
          return fixture.data.localReports.eventReport(
            actor: organizer,
            eventId: 'event-1',
          );
        }),
        organizerReportProvider.overrideWith((ref) async {
          organizerReportBuildCount++;
          return fixture.data.organizerReports.eventReport(
            actor: organizer,
            eventId: 'event-1',
          );
        }),
        organizerOperationalSummaryProvider.overrideWith((ref) async {
          operationalSummaryBuildCount++;
          return fixture.data.organizerReports.operationalSummary(
            actor: organizer,
          );
        }),
      ],
    );
    addTearDown(container.dispose);
    final reportSubscription = container.listen(reportProvider, (_, _) {});
    final recommendationsSubscription = container.listen(
      recommendationsProvider,
      (_, _) {},
    );
    final organizerReportSubscription = container.listen(
      organizerReportProvider,
      (_, _) {},
    );
    final operationalSummarySubscription = container.listen(
      organizerOperationalSummaryProvider,
      (_, _) {},
    );
    addTearDown(reportSubscription.close);
    addTearDown(recommendationsSubscription.close);
    addTearDown(organizerReportSubscription.close);
    addTearDown(operationalSummarySubscription.close);

    final initialReport = await container.read(reportProvider.future);
    final initialRecommendations = await container.read(
      recommendationsProvider.future,
    );
    final initialOrganizerReport = await container.read(
      organizerReportProvider.future,
    );
    final initialOperationalSummary = await container.read(
      organizerOperationalSummaryProvider.future,
    );
    expect(initialReport.ratingCount, 0);
    expect(initialOrganizerReport.ratingCount, 0);
    expect(initialOperationalSummary.ratingCount, 0);
    expect(initialRecommendations.map((session) => session.id), ['session-2']);

    await container
        .read(rateSessionControllerProvider.notifier)
        .rate(sessionId: 'session-1', stars: 4);

    final updatedReport = await container.read(reportProvider.future);
    final updatedRecommendations = await container.read(
      recommendationsProvider.future,
    );
    final updatedOrganizerReport = await container.read(
      organizerReportProvider.future,
    );
    final updatedOperationalSummary = await container.read(
      organizerOperationalSummaryProvider.future,
    );
    expect(updatedReport.ratingCount, 1);
    expect(updatedReport.averageRating, 4);
    expect(reportBuildCount, greaterThanOrEqualTo(2));
    expect(updatedOrganizerReport.ratingCount, 1);
    expect(updatedOperationalSummary.ratingCount, 1);
    expect(organizerReportBuildCount, greaterThanOrEqualTo(2));
    expect(operationalSummaryBuildCount, greaterThanOrEqualTo(2));
    expect(updatedRecommendations.map((session) => session.id), ['session-2']);
    final ratingStatus = await container.read(
      sessionRatingStatusProvider('session-1').future,
    );
    expect(ratingStatus.rating?.stars, 4);
  });

  test('يرفض تسجيل تقييم من دور غير المشارك قبل أي كتابة', () async {
    final fixture = await _ratingFixture();
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWith(
          (ref) async => _user('organizer-1', 'organizer'),
        ),
        localAppDataProvider.overrideWith((ref) async => fixture.data),
      ],
    );
    addTearDown(container.dispose);

    await expectLater(
      container
          .read(rateSessionControllerProvider.notifier)
          .rate(sessionId: 'session-1', stars: 5),
      throwsA(isA<SessionRatingFailure>()),
    );
    expect(
      await fixture.database.query(DatabaseConstants.sessionRatings),
      isEmpty,
    );
  });
}

Future<({LocalAppData data, SqfliteLocalDatabase database})>
_ratingFixture() async {
  final database = await openTestDatabase();
  final now = DateTime.now().toUtc();
  final firstStart = now.subtract(const Duration(hours: 2));
  final secondStart = now.add(const Duration(hours: 1));
  await database.insert(
    DatabaseConstants.users,
    userValues(id: 'organizer-1', role: 'organizer'),
  );
  await database.insert(
    DatabaseConstants.users,
    userValues(id: 'participant-1'),
  );
  await database.insert(
    DatabaseConstants.events,
    eventValues(id: 'event-1', organizerId: 'organizer-1'),
  );
  for (final (sessionId, title, startsAt) in [
    ('session-1', 'الجلسة الأولى', firstStart),
    ('session-2', 'الجلسة الثانية', secondStart),
  ]) {
    await database.insert(DatabaseConstants.sessions, {
      'id': sessionId,
      'event_id': 'event-1',
      'title': title,
      'description': '',
      'starts_at': startsAt.toIso8601String(),
      'ends_at': startsAt.add(const Duration(hours: 1)).toIso8601String(),
    });
  }
  await database.insert(DatabaseConstants.registrations, {
    'id': 'registration-1',
    'event_id': 'event-1',
    'user_id': 'participant-1',
    'created_at': now.subtract(const Duration(days: 1)).toIso8601String(),
  });
  await database.insert(DatabaseConstants.tickets, {
    'id': 'ticket-1',
    'registration_id': 'registration-1',
    'qr_nonce': 'nonce-fr08-test',
    'issued_at': now.subtract(const Duration(days: 1)).toIso8601String(),
    'status': 'used',
  });
  await database.insert(DatabaseConstants.attendance, {
    'id': 'attendance-1',
    'ticket_id': 'ticket-1',
    'session_id': 'session-1',
    'checked_in_at': firstStart
        .add(const Duration(minutes: 30))
        .toIso8601String(),
  });
  return (
    data: LocalAppData.testing(database, scopeUid: 'participant-1'),
    database: database,
  );
}

User _user(String id, String role) => User(
  id: id,
  name: 'مستخدم اختبار',
  email: '$id@example.test',
  role: role,
  createdAt: DateTime.utc(2026),
);
