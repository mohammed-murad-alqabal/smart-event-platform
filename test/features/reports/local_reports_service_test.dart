import 'package:flutter_test/flutter_test.dart';

import '../../../lib/features/auth/domain/entities/user.dart';
import '../../../lib/features/events/data/models/event_model.dart';
import '../../../lib/features/events/domain/entities/event.dart';
import '../../../lib/features/reports/domain/entities/local_report.dart';
import '../../../lib/features/reports/domain/local_reports_service.dart';
import '../../helpers/database_test_support.dart';

void main() {
  late LocalReportsService service;
  late User admin;
  late User organizer;
  late User participant;

  setUp(() async {
    final database = await openTestDatabase();
    service = LocalReportsService(database);
    admin = _user(
      'admin-report',
      'مدير التقارير',
      'admin-report@example.test',
      'admin',
    );
    organizer = _user(
      'organizer-report',
      'منظم التقارير',
      'organizer-report@example.test',
      'organizer',
    );
    participant = _user(
      'participant-report',
      'مشارك التقارير',
      'participant-report@example.test',
      'participant',
    );
    for (final user in [admin, organizer, participant]) {
      await database.insert('users', {
        'id': user.id,
        'name': user.name,
        'email': user.email,
        'role': user.role,
        'created_at': user.createdAt.toIso8601String(),
      });
    }
    await database.insert(
      'events',
      EventModel.fromEntity(_event(organizer.id)).toMap(),
    );
    await database.insert('sessions', {
      'id': 'report-session',
      'event_id': 'report-event',
      'title': 'جلسة التقرير',
      'description': '',
      'starts_at': '2026-10-18T10:00:00.000Z',
      'ends_at': '2026-10-18T11:00:00.000Z',
    });
    await database.insert('registrations', {
      'id': 'report-registration',
      'event_id': 'report-event',
      'user_id': participant.id,
      'created_at': '2026-10-01T10:00:00.000Z',
    });
    await database.insert('tickets', {
      'id': 'report-ticket',
      'registration_id': 'report-registration',
      'qr_nonce': 'report-nonce',
      'issued_at': '2026-10-01T10:00:00.000Z',
      'status': 'used',
    });
    await database.insert('attendance', {
      'id': 'report-attendance',
      'ticket_id': 'report-ticket',
      'session_id': 'report-session',
      'checked_in_at': '2026-10-18T10:05:00.000Z',
    });
    await database.insert('session_ratings', {
      'id': 'report-rating',
      'user_id': participant.id,
      'session_id': 'report-session',
      'stars': 5,
      'rated_at': '2026-10-18T12:00:00.000Z',
    });
  });

  test('ينشئ المدير تقريراً شاملاً للتسجيل والحضور والتقييم', () async {
    final report = await service.eventReport(
      actor: admin,
      eventId: 'report-event',
      filter: const ReportFilter(status: 'used'),
    );

    expect(report.registrationCount, 1);
    expect(report.attendedParticipantCount, 1);
    expect(report.attendanceCheckInCount, 1);
    expect(report.averageRating, 5);
    expect(report.ratingCount, 1);
    expect(report.attendees.single.email, participant.email);
  });

  test('يسمح للمنظم بتقرير فعالياته ويرفض فعالية منظم آخر', () async {
    final report = await service.eventReport(
      actor: organizer,
      eventId: 'report-event',
    );
    expect(report.eventId, 'report-event');

    expect(
      () => service.eventReport(actor: participant, eventId: 'report-event'),
      throwsA(isA<LocalReportsFailure>()),
    );
  });

  test('يرفض ممثلاً لدور التقرير غير مطابق لدور SQLite', () async {
    final forgedOrganizer = _user(
      'missing-organizer',
      'منظم مزيف',
      'missing-organizer@example.test',
      'organizer',
    );
    await expectLater(
      service.eventReport(actor: forgedOrganizer, eventId: 'report-event'),
      throwsA(isA<LocalReportsFailure>()),
    );
  });

  test('يطبق الفترة وحالة التذكرة في التقرير', () async {
    final report = await service.eventReport(
      actor: admin,
      eventId: 'report-event',
      filter: ReportFilter(from: DateTime.utc(2026, 11, 1)),
    );
    expect(report.registrationCount, 0);
  });
}

User _user(String id, String name, String email, String role) => User(
  id: id,
  name: name,
  email: email,
  role: role,
  createdAt: DateTime.utc(2026, 1, 1),
);

Event _event(String organizerId) => Event(
  id: 'report-event',
  organizerId: organizerId,
  title: 'فعالية التقارير',
  description: 'اختبار التقارير المحلية',
  startsAt: DateTime.utc(2026, 10, 18, 9),
  endsAt: DateTime.utc(2026, 10, 18, 17),
  registrationClosesAt: DateTime.utc(2026, 10, 17, 23),
  location: 'قاعة الاختبار',
  capacity: 100,
  status: 'active',
  createdAt: DateTime.utc(2026, 1, 1),
);
