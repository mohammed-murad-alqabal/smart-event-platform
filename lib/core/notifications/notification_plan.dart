import '../../features/events/domain/entities/event.dart';
import '../../features/program/domain/entities/session.dart';
import '../../features/organizer/domain/organizer_report_service.dart';

final class LocalReminder {
  const LocalReminder({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledAt,
  });

  final int id;
  final String title;
  final String body;
  final DateTime scheduledAt;
}

abstract final class NotificationPlan {
  static List<LocalReminder> forEvent({
    required Event event,
    required List<Session> sessions,
    DateTime? now,
  }) {
    final current = now ?? DateTime.now().toUtc();
    final reminders = <LocalReminder>[];
    final eventReminderAt = event.startsAt.toUtc().subtract(
      const Duration(hours: 24),
    );
    if (eventReminderAt.isAfter(current)) {
      reminders.add(
        LocalReminder(
          id: _id('${event.id}:event'),
          title: 'تذكير بالفعالية',
          body: 'تبدأ فعالية ${event.title} غداً.',
          scheduledAt: eventReminderAt,
        ),
      );
    }
    for (final session in sessions) {
      final sessionReminderAt = session.startsAt.toUtc().subtract(
        const Duration(minutes: 30),
      );
      if (!sessionReminderAt.isAfter(current)) continue;
      reminders.add(
        LocalReminder(
          id: _id('${event.id}:${session.id}:session'),
          title: 'تذكير بالجلسة',
          body: 'تبدأ جلسة ${session.title} بعد 30 دقيقة.',
          scheduledAt: sessionReminderAt,
        ),
      );
    }
    return reminders;
  }

  static List<int> idsForEvent(String eventId, List<Session> sessions) => [
    _id('$eventId:event'),
    ...sessions.map((session) => _id('$eventId:${session.id}:session')),
  ];

  static List<LocalReminder> forOrganizer({
    required OrganizerOperationalSummary summary,
    DateTime? now,
  }) {
    final current = now ?? DateTime.now().toUtc();
    final reminders = <LocalReminder>[];
    for (final event in summary.upcomingEvents) {
      final reminderAt = event.startsAt.toUtc().subtract(
        const Duration(hours: 2),
      );
      if (reminderAt.isAfter(current)) {
        reminders.add(
          LocalReminder(
            id: _id('organizer:${event.id}:upcoming'),
            title: 'فعالية قادمة',
            body: 'تبدأ فعالية ${event.title} بعد ساعتين.',
            scheduledAt: reminderAt,
          ),
        );
      }
    }
    for (final event in summary.lowCapacityEvents) {
      reminders.add(
        LocalReminder(
          id: _id('organizer:${event.id}:capacity'),
          title: 'تنبيه السعة',
          body: 'تقترب فعالية ${event.title} من الامتلاء.',
          scheduledAt: current.add(const Duration(minutes: 1)),
        ),
      );
    }
    return reminders;
  }

  static int _id(String value) {
    var hash = 0x811c9dc5;
    for (final codeUnit in value.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }
}
