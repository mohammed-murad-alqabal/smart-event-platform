import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/notifications/notification_plan.dart';
import '../../../lib/features/events/domain/entities/event.dart';
import '../../../lib/features/organizer/domain/organizer_report_service.dart';
import '../../../lib/features/program/domain/entities/session.dart';

void main() {
  final now = DateTime.utc(2026, 10, 1, 9);
  final event = Event(
    id: 'event-1',
    organizerId: 'organizer-1',
    title: 'ملتقى التقنية',
    description: '',
    startsAt: DateTime.utc(2026, 10, 2, 12),
    endsAt: DateTime.utc(2026, 10, 2, 18),
    registrationClosesAt: DateTime.utc(2026, 10, 2, 11),
    location: 'القاعة الرئيسية',
    capacity: 100,
    status: 'active',
    createdAt: DateTime.utc(2026, 1, 1),
  );

  test('ينشئ تذكير الفعالية والجلسة بمواعيد صحيحة', () {
    final session = Session(
      id: 'session-1',
      eventId: event.id,
      title: 'الافتتاح',
      description: '',
      startsAt: DateTime.utc(2026, 10, 2, 14),
      endsAt: DateTime.utc(2026, 10, 2, 15),
    );
    final plan = NotificationPlan.forEvent(
      event: event,
      sessions: [session],
      now: now,
    );

    expect(plan, hasLength(2));
    expect(plan[0].scheduledAt, DateTime.utc(2026, 10, 1, 12));
    expect(plan[1].scheduledAt, DateTime.utc(2026, 10, 2, 13, 30));
  });

  test('يتجاهل التذكيرات التي حان وقتها أو مضت', () {
    final session = Session(
      id: 'session-old',
      eventId: event.id,
      title: 'جلسة سابقة',
      description: '',
      startsAt: DateTime.utc(2026, 10, 1, 9, 20),
      endsAt: DateTime.utc(2026, 10, 1, 10),
    );
    expect(
      NotificationPlan.forEvent(
        event: event,
        sessions: [session],
        now: event.startsAt,
      ),
      isEmpty,
    );
  });

  test('يعيد معرفات ثابتة لإلغاء تذكيرات الفعالية', () {
    final ids = NotificationPlan.idsForEvent(event.id, const []);
    expect(ids, hasLength(1));
    expect(ids.single, greaterThan(0));
  });

  test('ينشئ تنبيه موعد الفعالية وتنبيه السعة للمنظم', () {
    final summary = OrganizerOperationalSummary(
      totalEvents: 1,
      upcomingEvents: [event],
      totalRegistrations: 98,
      totalCheckIns: 0,
      lowCapacityEvents: [event],
    );
    final plan = NotificationPlan.forOrganizer(summary: summary, now: now);

    expect(plan, hasLength(2));
    expect(plan.map((item) => item.id).toSet(), hasLength(2));
    expect(plan.any((item) => item.title == 'تنبيه السعة'), isTrue);
  });
}
