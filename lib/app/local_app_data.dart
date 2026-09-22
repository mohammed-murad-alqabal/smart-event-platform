import 'package:sqflite/sqflite.dart';

import '../core/database/database_constants.dart';
import '../core/database/local_database.dart';
import '../core/database/sqflite_local_database.dart';
import '../features/events/data/models/event_model.dart';
import '../features/events/data/models/registration_model.dart';
import '../features/events/data/repositories/event_repository_impl.dart';
import '../features/events/data/repositories/registration_repository_impl.dart';
import '../features/events/domain/entities/event.dart';
import '../features/program/data/models/session_model.dart';
import '../features/program/data/repositories/session_repository_impl.dart';
import '../features/program/domain/entities/session.dart';
import '../features/tickets/data/models/ticket_model.dart';
import '../features/tickets/data/repositories/ticket_repository_impl.dart';

final class LocalAppData {
  LocalAppData._(this.database) : events = EventRepositoryImpl(database), registrations = RegistrationRepositoryImpl(database), tickets = TicketRepositoryImpl(database), sessions = SessionRepositoryImpl(database);
  final LocalDatabase database;
  final EventRepositoryImpl events;
  final RegistrationRepositoryImpl registrations;
  final TicketRepositoryImpl tickets;
  final SessionRepositoryImpl sessions;

  static Future<LocalAppData> open() async { final data = LocalAppData._(SqfliteLocalDatabase()); await data.database.open(); await data._seedIfEmpty(); return data; }
  Future<List<Event>> listEvents({String? organizerId}) => events.list(organizerId: organizerId);
  Future<List<Session>> listSessions(String eventId) => sessions.listByEvent(eventId);

  Future<TicketModel?> currentTicket(String userId) async {
    final registrations = await database.query(DatabaseConstants.registrations, where: 'user_id = ?', whereArgs: [userId], orderBy: 'created_at DESC', limit: 1);
    if (registrations.isEmpty) return null;
    return tickets.findByRegistration(registrations.first['id']! as String);
  }

  Future<Event?> eventForTicket(TicketModel ticket) async {
    final registration = await database.findById(DatabaseConstants.registrations, ticket.registrationId);
    if (registration == null) return null;
    return events.findById(registration['event_id']! as String);
  }

  Future<TicketModel> registerForEvent({required String eventId, required String userId}) async {
    final existing = await registrations.findForUser(eventId, userId);
    if (existing != null) return (await tickets.findByRegistration(existing.id))!;
    final now = DateTime.now().toUtc();
    final registration = RegistrationModel(id: 'registration-$eventId-$userId', eventId: eventId, userId: userId, createdAt: now);
    await registrations.save(registration);
    final ticket = TicketModel(id: 'ticket-${registration.id}', registrationId: registration.id, qrNonce: 'nonce-${registration.id}', issuedAt: now, status: 'issued');
    await tickets.save(ticket);
    return ticket;
  }

  Future<void> saveSessionForUser({required String userId, required String sessionId}) async => database.insert(DatabaseConstants.savedSessions, {'id': 'saved-$userId-$sessionId', 'user_id': userId, 'session_id': sessionId, 'saved_at': DateTime.now().toUtc().toIso8601String()}, conflictAlgorithm: ConflictAlgorithm.ignore);

  Future<void> _seedIfEmpty() async {
    if ((await database.query(DatabaseConstants.events, limit: 1)).isNotEmpty) return;
    final now = DateTime.now().toUtc();
    await database.insert(DatabaseConstants.users, {'id': 'organizer-demo', 'name': 'المنظم التجريبي', 'email': 'organizer@example.test', 'role': 'organizer', 'created_at': now.toIso8601String()});
    await database.insert(DatabaseConstants.users, {'id': 'participant-demo', 'name': 'محمد مراد', 'email': 'participant@example.test', 'role': 'participant', 'created_at': now.toIso8601String()});
    final seeded = [
      EventModel(id: 'event-tech', organizerId: 'organizer-demo', title: 'ملتقى التقنية والابتكار', description: 'تجربة معرفية تجمع المهتمين والخبراء.', startsAt: now.add(const Duration(days: 30)), endsAt: now.add(const Duration(days: 30, hours: 8)), registrationClosesAt: now.add(const Duration(days: 28)), location: 'قاعة المؤتمرات الرئيسية', capacity: 500, status: 'active', createdAt: now),
      EventModel(id: 'event-entrepreneurship', organizerId: 'organizer-demo', title: 'يوم ريادة الأعمال', description: 'جلسات عملية حول بناء المنتجات والمشروعات.', startsAt: now.add(const Duration(days: 36)), endsAt: now.add(const Duration(days: 36, hours: 7)), location: 'مركز الابتكار الجامعي', capacity: 250, status: 'active', createdAt: now),
      EventModel(id: 'event-data', organizerId: 'organizer-demo', title: 'منتدى البيانات والذكاء الاصطناعي', description: 'حوارات تطبيقية في البيانات والذكاء الاصطناعي.', startsAt: now.add(const Duration(days: 45)), endsAt: now.add(const Duration(days: 45, hours: 8)), location: 'المسرح الكبير', capacity: 600, status: 'active', createdAt: now),
    ];
    for (final event in seeded) { await events.save(event); await database.insert(DatabaseConstants.rooms, {'id': 'room-${event.id}', 'event_id': event.id, 'name': 'القاعة الرئيسية', 'capacity': event.capacity}); await database.insert(DatabaseConstants.sessions, SessionModel(id: 'session-${event.id}', eventId: event.id, roomId: 'room-${event.id}', title: 'الجلسة الافتتاحية', description: 'جلسة تمهيدية للفعالية.', startsAt: event.startsAt, endsAt: event.startsAt.add(const Duration(hours: 1)), maxAttendees: event.capacity).toMap()); }
  }
}
