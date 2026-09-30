import '../../../core/database/database_constants.dart';
import '../../../core/database/local_database.dart';
import '../../auth/domain/entities/user.dart';
import '../../events/data/models/event_model.dart';
import '../../events/domain/entities/event.dart';
import '../../program/data/models/session_model.dart';
import '../../program/domain/entities/session.dart';
import '../../program/data/models/room_model.dart';
import '../../program/data/models/speaker_model.dart';
import '../../program/domain/entities/room.dart';
import '../../program/domain/entities/speaker.dart';

final class OrganizerCrudFailure implements Exception {
  const OrganizerCrudFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

final class OrganizerAttendee {
  const OrganizerAttendee({
    required this.userId,
    required this.name,
    required this.email,
    required this.eventId,
    required this.eventTitle,
    required this.registeredAt,
    required this.ticketStatus,
    required this.attendedSessions,
  });

  final String userId;
  final String name;
  final String email;
  final String eventId;
  final String eventTitle;
  final DateTime registeredAt;
  final String? ticketStatus;
  final int attendedSessions;

  bool get hasAttended => attendedSessions > 0;
}

final class OrganizerAttendanceRecord {
  const OrganizerAttendanceRecord({
    required this.userName,
    required this.email,
    required this.eventId,
    required this.eventTitle,
    required this.sessionId,
    required this.sessionTitle,
    required this.checkedInAt,
    required this.ticketId,
  });

  final String userName;
  final String email;
  final String eventId;
  final String eventTitle;
  final String sessionId;
  final String sessionTitle;
  final DateTime checkedInAt;
  final String ticketId;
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

  Future<List<Room>> listRooms({
    required User actor,
    required String eventId,
  }) async {
    _requireOrganizer(actor);
    await _requireOwnedEvent(actor, eventId);
    final rows = await database.query(
      DatabaseConstants.rooms,
      where: 'event_id = ?',
      whereArgs: [eventId],
      orderBy: 'name ASC',
    );
    return rows.map(RoomModel.fromMap).toList();
  }

  Future<Room> createRoom({required User actor, required Room room}) async {
    _requireOrganizer(actor);
    await _requireOwnedEvent(actor, room.eventId);
    _validateRoom(room);
    await database.insert(
      DatabaseConstants.rooms,
      RoomModel.fromEntity(room).toMap(),
    );
    return room;
  }

  Future<Room> updateRoom({required User actor, required Room room}) async {
    _requireOrganizer(actor);
    await _requireOwnedEvent(actor, room.eventId);
    _validateRoom(room);
    final changed = await database.update(
      DatabaseConstants.rooms,
      RoomModel.fromEntity(room).toMap(),
      where: 'id = ? AND event_id = ?',
      whereArgs: [room.id, room.eventId],
    );
    if (changed == 0)
      throw const OrganizerCrudFailure('القاعة غير موجودة ضمن فعاليتك.');
    return room;
  }

  Future<void> deleteRoom({required User actor, required String roomId}) async {
    _requireOrganizer(actor);
    final row = await database.findById(DatabaseConstants.rooms, roomId);
    if (row == null) throw const OrganizerCrudFailure('القاعة غير موجودة.');
    await _requireOwnedEvent(actor, row['event_id']! as String);
    await database.delete(
      DatabaseConstants.rooms,
      where: 'id = ?',
      whereArgs: [roomId],
    );
  }

  Future<List<Speaker>> listSpeakers({
    required User actor,
    required String eventId,
  }) async {
    _requireOrganizer(actor);
    await _requireOwnedEvent(actor, eventId);
    final rows = await database.query(
      DatabaseConstants.speakers,
      where: 'event_id = ?',
      whereArgs: [eventId],
      orderBy: 'name ASC',
    );
    return rows.map(SpeakerModel.fromMap).toList();
  }

  Future<Speaker> createSpeaker({
    required User actor,
    required Speaker speaker,
  }) async {
    _requireOrganizer(actor);
    await _requireOwnedEvent(actor, speaker.eventId);
    _validateSpeaker(speaker);
    await database.insert(
      DatabaseConstants.speakers,
      SpeakerModel.fromEntity(speaker).toMap(),
    );
    return speaker;
  }

  Future<Speaker> updateSpeaker({
    required User actor,
    required Speaker speaker,
  }) async {
    _requireOrganizer(actor);
    await _requireOwnedEvent(actor, speaker.eventId);
    _validateSpeaker(speaker);
    final changed = await database.update(
      DatabaseConstants.speakers,
      SpeakerModel.fromEntity(speaker).toMap(),
      where: 'id = ? AND event_id = ?',
      whereArgs: [speaker.id, speaker.eventId],
    );
    if (changed == 0)
      throw const OrganizerCrudFailure('المتحدث غير موجود ضمن فعاليتك.');
    return speaker;
  }

  Future<void> deleteSpeaker({
    required User actor,
    required String speakerId,
  }) async {
    _requireOrganizer(actor);
    final row = await database.findById(DatabaseConstants.speakers, speakerId);
    if (row == null) throw const OrganizerCrudFailure('المتحدث غير موجود.');
    await _requireOwnedEvent(actor, row['event_id']! as String);
    await database.delete(
      DatabaseConstants.speakers,
      where: 'id = ?',
      whereArgs: [speakerId],
    );
  }

  Future<List<OrganizerAttendee>> listAttendees({
    required User actor,
    String? eventId,
  }) async {
    _requireOrganizer(actor);
    final events = await listEvents(actor);
    final selectedEvents = eventId == null
        ? events
        : events.where((event) => event.id == eventId).toList();
    if (eventId != null && selectedEvents.isEmpty) {
      throw const OrganizerCrudFailure(
        'لا تملك صلاحية قراءة مشاركي هذه الفعالية.',
      );
    }
    final attendees = <OrganizerAttendee>[];
    for (final event in selectedEvents) {
      final registrations = await database.query(
        DatabaseConstants.registrations,
        where: 'event_id = ?',
        whereArgs: [event.id],
        orderBy: 'created_at DESC',
      );
      for (final registration in registrations) {
        final user = await database.findById(
          DatabaseConstants.users,
          registration['user_id']! as String,
        );
        if (user == null) continue;
        final tickets = await database.query(
          DatabaseConstants.tickets,
          where: 'registration_id = ?',
          whereArgs: [registration['id']],
          limit: 1,
        );
        final ticket = tickets.isEmpty ? null : tickets.first;
        var attendedSessions = 0;
        if (ticket != null) {
          final attendance = await database.query(
            DatabaseConstants.attendance,
            where: 'ticket_id = ?',
            whereArgs: [ticket['id']],
          );
          attendedSessions = attendance.length;
        }
        attendees.add(
          OrganizerAttendee(
            userId: user['id']! as String,
            name: user['name']! as String,
            email: user['email']! as String,
            eventId: event.id,
            eventTitle: event.title,
            registeredAt: DateTime.parse(registration['created_at']! as String),
            ticketStatus: ticket?['status'] as String?,
            attendedSessions: attendedSessions,
          ),
        );
      }
    }
    return attendees;
  }

  Future<List<OrganizerAttendanceRecord>> listAttendanceLog({
    required User actor,
    required String eventId,
  }) async {
    _requireOrganizer(actor);
    final event = await _requireOwnedEvent(actor, eventId);
    final sessions = await database.query(
      DatabaseConstants.sessions,
      where: 'event_id = ?',
      whereArgs: [event.id],
    );
    final records = <OrganizerAttendanceRecord>[];
    for (final session in sessions) {
      final rows = await database.query(
        DatabaseConstants.attendance,
        where: 'session_id = ?',
        whereArgs: [session['id']],
        orderBy: 'checked_in_at DESC',
      );
      for (final attendance in rows) {
        final ticket = await database.findById(
          DatabaseConstants.tickets,
          attendance['ticket_id']! as String,
        );
        if (ticket == null) continue;
        final registrations = await database.query(
          DatabaseConstants.registrations,
          where: 'id = ? AND event_id = ?',
          whereArgs: [ticket['registration_id'], event.id],
          limit: 1,
        );
        if (registrations.isEmpty) continue;
        final user = await database.findById(
          DatabaseConstants.users,
          registrations.first['user_id']! as String,
        );
        if (user == null) continue;
        records.add(
          OrganizerAttendanceRecord(
            userName: user['name']! as String,
            email: user['email']! as String,
            eventId: event.id,
            eventTitle: event.title,
            sessionId: session['id']! as String,
            sessionTitle: session['title']! as String,
            checkedInAt: DateTime.parse(attendance['checked_in_at']! as String),
            ticketId: ticket['id']! as String,
          ),
        );
      }
    }
    return records;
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

  void _validateRoom(Room room) {
    if (room.name.trim().isEmpty) {
      throw const OrganizerCrudFailure('اسم القاعة مطلوب.');
    }
    if (room.capacity <= 0) {
      throw const OrganizerCrudFailure('سعة القاعة يجب أن تكون أكبر من صفر.');
    }
  }

  void _validateSpeaker(Speaker speaker) {
    if (speaker.name.trim().isEmpty) {
      throw const OrganizerCrudFailure('اسم المتحدث مطلوب.');
    }
  }
}
