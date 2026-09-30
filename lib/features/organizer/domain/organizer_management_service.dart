import '../../../core/database/database_constants.dart';
import '../../../core/database/local_database.dart';
import '../../auth/domain/entities/user.dart';
import '../../events/data/models/event_model.dart';
import '../../events/domain/entities/event.dart';
import '../../program/data/models/session_model.dart';
import '../../program/domain/entities/session.dart';

final class OrganizerCrudFailure implements Exception {
  const OrganizerCrudFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// حالات الاستخدام المحلية التي تسمح للمنظم بإدارة محتواه فقط.
final class OrganizerManagementService {
  const OrganizerManagementService(this.database);

  final LocalDatabase database;

  Future<List<Event>> listEvents(User actor) async {
    _requireOrganizer(actor);
    final rows = await database.query(
      DatabaseConstants.events,
      where: 'organizer_id = ?',
      whereArgs: [actor.id],
      orderBy: 'starts_at ASC',
    );
    return rows.map(EventModel.fromMap).toList();
  }

  Future<Event> createEvent({required User actor, required Event event}) async {
    _requireOrganizer(actor);
    _validateEvent(event);
    if (event.organizerId != actor.id) {
      throw const OrganizerCrudFailure('لا يمكنك إنشاء فعالية باسم منظم آخر.');
    }
    await database.insert(
      DatabaseConstants.events,
      EventModel.fromEntity(event).toMap(),
    );
    return event;
  }

  Future<Event> updateEvent({required User actor, required Event event}) async {
    _requireOrganizer(actor);
    _validateEvent(event);
    await _requireOwnedEvent(actor, event.id);
    if (event.organizerId != actor.id) {
      throw const OrganizerCrudFailure(
        'لا يمكنك نقل ملكية الفعالية إلى منظم آخر.',
      );
    }
    final changed = await database.update(
      DatabaseConstants.events,
      EventModel.fromEntity(event).toMap(),
      where: 'id = ? AND organizer_id = ?',
      whereArgs: [event.id, actor.id],
    );
    if (changed == 0)
      throw const OrganizerCrudFailure('لم يتم تعديل الفعالية.');
    return event;
  }

  Future<void> deleteEvent({
    required User actor,
    required String eventId,
  }) async {
    _requireOrganizer(actor);
    await _requireOwnedEvent(actor, eventId);
    await database.delete(
      DatabaseConstants.events,
      where: 'id = ? AND organizer_id = ?',
      whereArgs: [eventId, actor.id],
    );
  }

  Future<List<Session>> listSessions({
    required User actor,
    required String eventId,
  }) async {
    _requireOrganizer(actor);
    await _requireOwnedEvent(actor, eventId);
    final rows = await database.query(
      DatabaseConstants.sessions,
      where: 'event_id = ?',
      whereArgs: [eventId],
      orderBy: 'starts_at ASC',
    );
    return rows.map(SessionModel.fromMap).toList();
  }

  Future<Session> createSession({
    required User actor,
    required Session session,
  }) async {
    _requireOrganizer(actor);
    final event = await _requireOwnedEvent(actor, session.eventId);
    await _validateSession(session, event);
    await database.insert(
      DatabaseConstants.sessions,
      SessionModel.fromEntity(session).toMap(),
    );
    return session;
  }

  Future<Session> updateSession({
    required User actor,
    required Session session,
  }) async {
    _requireOrganizer(actor);
    final event = await _requireOwnedEvent(actor, session.eventId);
    await _validateSession(session, event);
    final existing = await database.findById(
      DatabaseConstants.sessions,
      session.id,
    );
    if (existing == null || existing['event_id'] != session.eventId) {
      throw const OrganizerCrudFailure('الجلسة غير موجودة ضمن فعاليتك.');
    }
    final changed = await database.update(
      DatabaseConstants.sessions,
      SessionModel.fromEntity(session).toMap(),
      where: 'id = ? AND event_id = ?',
      whereArgs: [session.id, session.eventId],
    );
    if (changed == 0) throw const OrganizerCrudFailure('لم يتم تعديل الجلسة.');
    return session;
  }

  Future<void> deleteSession({
    required User actor,
    required String sessionId,
  }) async {
    _requireOrganizer(actor);
    final session = await database.findById(
      DatabaseConstants.sessions,
      sessionId,
    );
    if (session == null) throw const OrganizerCrudFailure('الجلسة غير موجودة.');
    await _requireOwnedEvent(actor, session['event_id']! as String);
    await database.delete(
      DatabaseConstants.sessions,
      where: 'id = ? AND event_id = ?',
      whereArgs: [sessionId, session['event_id']],
    );
  }

  void _requireOrganizer(User actor) {
    if (actor.role != 'organizer') {
      throw const OrganizerCrudFailure('هذه العملية متاحة للمنظم فقط.');
    }
  }

  Future<Event> _requireOwnedEvent(User actor, String eventId) async {
    final row = await database.query(
      DatabaseConstants.events,
      where: 'id = ? AND organizer_id = ?',
      whereArgs: [eventId, actor.id],
      limit: 1,
    );
    if (row.isEmpty) {
      throw const OrganizerCrudFailure('لا تملك صلاحية إدارة هذه الفعالية.');
    }
    return EventModel.fromMap(row.first);
  }

  void _validateEvent(Event event) {
    if (event.title.trim().isEmpty) {
      throw const OrganizerCrudFailure('اسم الفعالية مطلوب.');
    }
    if (event.location.trim().isEmpty) {
      throw const OrganizerCrudFailure('موقع الفعالية مطلوب.');
    }
    if (event.capacity <= 0) {
      throw const OrganizerCrudFailure('السعة يجب أن تكون أكبر من صفر.');
    }
    if (!event.endsAt.isAfter(event.startsAt)) {
      throw const OrganizerCrudFailure('يجب أن يكون وقت النهاية بعد البداية.');
    }
    if (event.registrationClosesAt != null &&
        !event.registrationClosesAt!.isBefore(event.startsAt)) {
      throw const OrganizerCrudFailure('يجب إغلاق التسجيل قبل بداية الفعالية.');
    }
    const statuses = {'draft', 'active', 'completed', 'archived'};
    if (!statuses.contains(event.status)) {
      throw const OrganizerCrudFailure('حالة الفعالية غير صالحة.');
    }
  }

  Future<void> _validateSession(Session session, Event event) async {
    if (session.title.trim().isEmpty) {
      throw const OrganizerCrudFailure('عنوان الجلسة مطلوب.');
    }
    if (!session.endsAt.isAfter(session.startsAt)) {
      throw const OrganizerCrudFailure('يجب أن تكون نهاية الجلسة بعد بدايتها.');
    }
    if (session.startsAt.isBefore(event.startsAt) ||
        session.endsAt.isAfter(event.endsAt)) {
      throw const OrganizerCrudFailure('يجب أن تقع الجلسة داخل فترة الفعالية.');
    }
    if (session.maxAttendees != null &&
        (session.maxAttendees! <= 0 ||
            session.maxAttendees! > event.capacity)) {
      throw const OrganizerCrudFailure(
        'سعة الجلسة غير صالحة بالنسبة لسعة الفعالية.',
      );
    }
    if (session.roomId != null) {
      final rooms = await database.query(
        DatabaseConstants.rooms,
        where: 'id = ? AND event_id = ?',
        whereArgs: [session.roomId, event.id],
        limit: 1,
      );
      if (rooms.isEmpty)
        throw const OrganizerCrudFailure('القاعة لا تتبع هذه الفعالية.');
    }
    if (session.speakerId != null) {
      final speakers = await database.query(
        DatabaseConstants.speakers,
        where: 'id = ? AND event_id = ?',
        whereArgs: [session.speakerId, event.id],
        limit: 1,
      );
      if (speakers.isEmpty) {
        throw const OrganizerCrudFailure('المتحدث لا يتبع هذه الفعالية.');
      }
    }
  }
}
