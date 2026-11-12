import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_constants.dart';
import '../../../core/database/local_database.dart';
import '../../../core/sync/sync_operation.dart';
import '../../../core/sync/sync_queue_repository.dart';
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
    this.ticketId,
  });

  final String userId;
  final String name;
  final String email;
  final String eventId;
  final String eventTitle;
  final DateTime registeredAt;
  final String? ticketStatus;
  final int attendedSessions;
  final String? ticketId;

  bool get hasAttended => attendedSessions > 0;
}

final class OrganizerBadgeRecord {
  const OrganizerBadgeRecord({
    required this.participantName,
    required this.ticketId,
    required this.qrNonce,
  });

  final String participantName;
  final String ticketId;
  final String qrNonce;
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
  OrganizerManagementService(this.database)
    : _syncQueue = SyncQueueRepository(database);

  final LocalDatabase database;
  final SyncQueueRepository _syncQueue;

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
    await database.transaction((tx) async {
      await tx.insert(
        DatabaseConstants.events,
        EventModel.fromEntity(event).toMap(),
      );
      await _enqueue(
        tx,
        actor,
        entityType: 'event',
        entityId: event.id,
        operation: SyncOperationType.create,
        payload: EventModel.fromEntity(event).toMap(),
      );
    });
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
    await database.transaction((tx) async {
      final sessions = await tx.query(
        DatabaseConstants.sessions,
        columns: const [
          'id',
          'starts_at',
          'ends_at',
          'max_attendees',
          'room_id',
        ],
        where: 'event_id = ?',
        whereArgs: [event.id],
      );
      for (final session in sessions) {
        final startsAt = DateTime.parse(session['starts_at']! as String);
        final endsAt = DateTime.parse(session['ends_at']! as String);
        if (startsAt.isBefore(event.startsAt) || endsAt.isAfter(event.endsAt)) {
          throw const OrganizerCrudFailure(
            'تعديل فترة الفعالية سيُخرج جلسة قائمة عن وقتها؛ عدّل الجلسة أولاً.',
          );
        }
        final sessionCapacity = session['max_attendees'] as int?;
        if (sessionCapacity != null && sessionCapacity > event.capacity) {
          throw const OrganizerCrudFailure(
            'سعة الفعالية الجديدة أقل من سعة جلسة قائمة؛ عدّل الجلسة أولاً.',
          );
        }
        final roomId = session['room_id'] as String?;
        if (roomId != null && sessionCapacity != null) {
          final rooms = await tx.query(
            DatabaseConstants.rooms,
            columns: const ['capacity'],
            where: 'id = ? AND event_id = ?',
            whereArgs: [roomId, event.id],
            limit: 1,
          );
          if (rooms.isNotEmpty &&
              sessionCapacity > (rooms.first['capacity']! as int)) {
            throw const OrganizerCrudFailure(
              'سعة إحدى الجلسات تتجاوز سعة قاعتها؛ صحّح الجلسة قبل تعديل الفعالية.',
            );
          }
        }
      }
      final changed = await tx.update(
        DatabaseConstants.events,
        EventModel.fromEntity(event).toMap(),
        where: 'id = ? AND organizer_id = ?',
        whereArgs: [event.id, actor.id],
      );
      if (changed == 0)
        throw const OrganizerCrudFailure('لم يتم تعديل الفعالية.');
      await _enqueue(
        tx,
        actor,
        entityType: 'event',
        entityId: event.id,
        operation: SyncOperationType.update,
        payload: EventModel.fromEntity(event).toMap(),
      );
    });
    return event;
  }

  Future<void> deleteEvent({
    required User actor,
    required String eventId,
  }) async {
    _requireOrganizer(actor);
    final event = await _requireOwnedEvent(actor, eventId);
    await database.transaction((tx) async {
      for (final (table, type) in <(String, String)>[
        (DatabaseConstants.sessions, 'session'),
        (DatabaseConstants.rooms, 'room'),
        (DatabaseConstants.speakers, 'speaker'),
      ]) {
        final children = await tx.query(
          table,
          where: 'event_id = ?',
          whereArgs: [eventId],
        );
        for (final child in children) {
          await _enqueue(
            tx,
            actor,
            entityType: type,
            entityId: child['id']! as String,
            operation: SyncOperationType.delete,
            payload: {...child, 'organizer_id': actor.id},
          );
        }
      }
      final changed = await tx.delete(
        DatabaseConstants.events,
        where: 'id = ? AND organizer_id = ?',
        whereArgs: [eventId, actor.id],
      );
      if (changed == 0)
        throw const OrganizerCrudFailure('لم يتم حذف الفعالية.');
      await _enqueue(
        tx,
        actor,
        entityType: 'event',
        entityId: eventId,
        operation: SyncOperationType.delete,
        payload: EventModel.fromEntity(event).toMap(),
      );
    });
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
    await database.transaction((tx) async {
      await tx.insert(
        DatabaseConstants.sessions,
        SessionModel.fromEntity(session).toMap(),
      );
      await _enqueue(
        tx,
        actor,
        entityType: 'session',
        entityId: session.id,
        operation: SyncOperationType.create,
        payload: {
          ...SessionModel.fromEntity(session).toMap(),
          'organizer_id': actor.id,
        },
      );
    });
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
    await database.transaction((tx) async {
      final changed = await tx.update(
        DatabaseConstants.sessions,
        SessionModel.fromEntity(session).toMap(),
        where: 'id = ? AND event_id = ?',
        whereArgs: [session.id, session.eventId],
      );
      if (changed == 0)
        throw const OrganizerCrudFailure('لم يتم تعديل الجلسة.');
      await _enqueue(
        tx,
        actor,
        entityType: 'session',
        entityId: session.id,
        operation: SyncOperationType.update,
        payload: {
          ...SessionModel.fromEntity(session).toMap(),
          'organizer_id': actor.id,
        },
      );
    });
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
    await database.transaction((tx) async {
      final changed = await tx.delete(
        DatabaseConstants.sessions,
        where: 'id = ? AND event_id = ?',
        whereArgs: [sessionId, session['event_id']],
      );
      if (changed == 0) throw const OrganizerCrudFailure('لم يتم حذف الجلسة.');
      await _enqueue(
        tx,
        actor,
        entityType: 'session',
        entityId: sessionId,
        operation: SyncOperationType.delete,
        payload: {...session, 'organizer_id': actor.id},
      );
    });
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
    await database.transaction((tx) async {
      await tx.insert(
        DatabaseConstants.rooms,
        RoomModel.fromEntity(room).toMap(),
      );
      await _enqueue(
        tx,
        actor,
        entityType: 'room',
        entityId: room.id,
        operation: SyncOperationType.create,
        payload: {
          ...RoomModel.fromEntity(room).toMap(),
          'organizer_id': actor.id,
        },
      );
    });
    return room;
  }

  Future<Room> updateRoom({required User actor, required Room room}) async {
    _requireOrganizer(actor);
    await _requireOwnedEvent(actor, room.eventId);
    _validateRoom(room);
    await database.transaction((tx) async {
      final assignedSessions = await tx.query(
        DatabaseConstants.sessions,
        columns: const ['max_attendees'],
        where: 'room_id = ? AND event_id = ?',
        whereArgs: [room.id, room.eventId],
      );
      if (assignedSessions.any((session) {
        final capacity = session['max_attendees'] as int?;
        return capacity != null && capacity > room.capacity;
      })) {
        throw const OrganizerCrudFailure(
          'لا يمكن خفض سعة القاعة عن سعة جلسة مرتبطة بها.',
        );
      }
      final changed = await tx.update(
        DatabaseConstants.rooms,
        RoomModel.fromEntity(room).toMap(),
        where: 'id = ? AND event_id = ?',
        whereArgs: [room.id, room.eventId],
      );
      if (changed == 0)
        throw const OrganizerCrudFailure('القاعة غير موجودة ضمن فعاليتك.');
      await _enqueue(
        tx,
        actor,
        entityType: 'room',
        entityId: room.id,
        operation: SyncOperationType.update,
        payload: {
          ...RoomModel.fromEntity(room).toMap(),
          'organizer_id': actor.id,
        },
      );
    });
    return room;
  }

  Future<void> deleteRoom({required User actor, required String roomId}) async {
    _requireOrganizer(actor);
    final row = await database.findById(DatabaseConstants.rooms, roomId);
    if (row == null) throw const OrganizerCrudFailure('القاعة غير موجودة.');
    await _requireOwnedEvent(actor, row['event_id']! as String);
    await database.transaction((tx) async {
      final assignedSessions = await tx.query(
        DatabaseConstants.sessions,
        columns: const ['id'],
        where: 'room_id = ? AND event_id = ?',
        whereArgs: [roomId, row['event_id']],
        limit: 1,
      );
      if (assignedSessions.isNotEmpty) {
        throw const OrganizerCrudFailure(
          'لا يمكن حذف القاعة قبل نقل الجلسات المرتبطة بها.',
        );
      }
      await tx.delete(
        DatabaseConstants.rooms,
        where: 'id = ?',
        whereArgs: [roomId],
      );
      await _enqueue(
        tx,
        actor,
        entityType: 'room',
        entityId: roomId,
        operation: SyncOperationType.delete,
        payload: {...row, 'organizer_id': actor.id},
      );
    });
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
    await database.transaction((tx) async {
      await tx.insert(
        DatabaseConstants.speakers,
        SpeakerModel.fromEntity(speaker).toMap(),
      );
      await _enqueue(
        tx,
        actor,
        entityType: 'speaker',
        entityId: speaker.id,
        operation: SyncOperationType.create,
        payload: {
          ...SpeakerModel.fromEntity(speaker).toMap(),
          'organizer_id': actor.id,
        },
      );
    });
    return speaker;
  }

  Future<Speaker> updateSpeaker({
    required User actor,
    required Speaker speaker,
  }) async {
    _requireOrganizer(actor);
    await _requireOwnedEvent(actor, speaker.eventId);
    _validateSpeaker(speaker);
    await database.transaction((tx) async {
      final changed = await tx.update(
        DatabaseConstants.speakers,
        SpeakerModel.fromEntity(speaker).toMap(),
        where: 'id = ? AND event_id = ?',
        whereArgs: [speaker.id, speaker.eventId],
      );
      if (changed == 0)
        throw const OrganizerCrudFailure('المتحدث غير موجود ضمن فعاليتك.');
      await _enqueue(
        tx,
        actor,
        entityType: 'speaker',
        entityId: speaker.id,
        operation: SyncOperationType.update,
        payload: {
          ...SpeakerModel.fromEntity(speaker).toMap(),
          'organizer_id': actor.id,
        },
      );
    });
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
    await database.transaction((tx) async {
      final assignedSessions = await tx.query(
        DatabaseConstants.sessions,
        columns: const ['id'],
        where: 'speaker_id = ? AND event_id = ?',
        whereArgs: [speakerId, row['event_id']],
        limit: 1,
      );
      if (assignedSessions.isNotEmpty) {
        throw const OrganizerCrudFailure(
          'لا يمكن حذف المتحدث قبل إزالة ربطه بالجلسات.',
        );
      }
      await tx.delete(
        DatabaseConstants.speakers,
        where: 'id = ?',
        whereArgs: [speakerId],
      );
      await _enqueue(
        tx,
        actor,
        entityType: 'speaker',
        entityId: speakerId,
        operation: SyncOperationType.delete,
        payload: {...row, 'organizer_id': actor.id},
      );
    });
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
    if (selectedEvents.isEmpty) return const <OrganizerAttendee>[];

    final eventById = {for (final event in selectedEvents) event.id: event};
    final eventIds = eventById.keys.toSet();
    final sessionRows = await _queryForIds(
      DatabaseConstants.sessions,
      'event_id',
      eventIds,
      columns: const ['id', 'event_id'],
    );
    final eventBySessionId = {
      for (final row in sessionRows)
        row['id']! as String: row['event_id']! as String,
    };
    final registrations = await _queryForIds(
      DatabaseConstants.registrations,
      'event_id',
      eventIds,
      columns: const ['id', 'event_id', 'user_id', 'created_at'],
      orderBy: 'created_at DESC, id ASC',
    );
    if (registrations.isEmpty) return const <OrganizerAttendee>[];

    final registrationIds = registrations
        .map((row) => row['id']! as String)
        .toSet();
    final userIds = registrations
        .map((row) => row['user_id']! as String)
        .toSet();
    final userRows = await _queryForIds(
      DatabaseConstants.users,
      'id',
      userIds,
      columns: const ['id', 'name', 'email'],
    );
    final usersById = {for (final row in userRows) row['id']! as String: row};
    final ticketRows = await _queryForIds(
      DatabaseConstants.tickets,
      'registration_id',
      registrationIds,
      columns: const ['id', 'registration_id', 'status'],
    );
    final ticketByRegistrationId = {
      for (final row in ticketRows) row['registration_id']! as String: row,
    };
    final eventByTicketId = {
      for (final registration in registrations)
        if (ticketByRegistrationId[registration['id']! as String]
            case final ticket?)
          ticket['id']! as String: registration['event_id']! as String,
    };
    final attendanceByTicketId = <String, int>{};
    if (eventByTicketId.isNotEmpty && eventBySessionId.isNotEmpty) {
      final attendanceRows = await _queryForIds(
        DatabaseConstants.attendance,
        'ticket_id',
        eventByTicketId.keys,
        columns: const ['ticket_id', 'session_id'],
      );
      for (final row in attendanceRows) {
        final ticketId = row['ticket_id']! as String;
        final sessionEventId = eventBySessionId[row['session_id']! as String];
        if (sessionEventId != null &&
            sessionEventId == eventByTicketId[ticketId]) {
          attendanceByTicketId[ticketId] =
              (attendanceByTicketId[ticketId] ?? 0) + 1;
        }
      }
    }

    final eventOrder = {
      for (var index = 0; index < selectedEvents.length; index++)
        selectedEvents[index].id: index,
    };
    registrations.sort((left, right) {
      final leftEvent = left['event_id']! as String;
      final rightEvent = right['event_id']! as String;
      final byEvent = eventOrder[leftEvent]!.compareTo(eventOrder[rightEvent]!);
      if (byEvent != 0) return byEvent;
      final byDate = (right['created_at']! as String).compareTo(
        left['created_at']! as String,
      );
      return byDate != 0
          ? byDate
          : (left['id']! as String).compareTo(right['id']! as String);
    });

    final attendees = <OrganizerAttendee>[];
    for (final registration in registrations) {
      final user = usersById[registration['user_id']! as String];
      if (user == null) continue;
      final registrationId = registration['id']! as String;
      final ticket = ticketByRegistrationId[registrationId];
      final ticketId = ticket?['id'] as String?;
      final event = eventById[registration['event_id']! as String]!;
      attendees.add(
        OrganizerAttendee(
          userId: user['id']! as String,
          name: user['name']! as String,
          email: user['email']! as String,
          eventId: event.id,
          eventTitle: event.title,
          registeredAt: DateTime.parse(registration['created_at']! as String),
          ticketStatus: ticket?['status'] as String?,
          attendedSessions: ticketId == null
              ? 0
              : attendanceByTicketId[ticketId] ?? 0,
          ticketId: ticketId,
        ),
      );
    }
    return attendees;
  }

  /// يعيد فقط التذاكر الصادرة في SQLite لهذه الفعالية التي يملكها المنظم.
  /// لا يصل إلى roster الكتالوج السحابي أو قواعد UID أخرى.
  Future<List<OrganizerBadgeRecord>> listIssuedBadgeRecords({
    required User actor,
    required String eventId,
  }) async {
    _requireOrganizer(actor);
    final event = await _requireOwnedEvent(actor, eventId);

    return database.transaction((tx) async {
      final registrations = await tx.query(
        DatabaseConstants.registrations,
        columns: const ['id', 'user_id'],
        where: 'event_id = ?',
        whereArgs: [event.id],
        orderBy: 'created_at ASC, id ASC',
      );
      if (registrations.isEmpty) return const <OrganizerBadgeRecord>[];

      final registrationById = {
        for (final row in registrations) row['id']! as String: row,
      };
      final registrationIds = registrationById.keys.toList(growable: false);
      final ticketRows = <Map<String, Object?>>[];
      for (var offset = 0; offset < registrationIds.length; offset += 900) {
        final ids = registrationIds.skip(offset).take(900).toList();
        ticketRows.addAll(
          await tx.query(
            DatabaseConstants.tickets,
            columns: const ['id', 'registration_id', 'qr_nonce', 'status'],
            where:
                'status = ? AND registration_id IN (${List.filled(ids.length, '?').join(', ')})',
            whereArgs: ['issued', ...ids],
          ),
        );
      }
      if (ticketRows.isEmpty) return const <OrganizerBadgeRecord>[];

      final userIds = ticketRows
          .map((ticket) {
            final registration =
                registrationById[ticket['registration_id']! as String]!;
            return registration['user_id']! as String;
          })
          .toSet()
          .toList(growable: false);
      final userNames = <String, String>{};
      for (var offset = 0; offset < userIds.length; offset += 900) {
        final ids = userIds.skip(offset).take(900).toList();
        final userRows = await tx.query(
          DatabaseConstants.users,
          columns: const ['id', 'name'],
          where: 'id IN (${List.filled(ids.length, '?').join(', ')})',
          whereArgs: ids,
        );
        for (final row in userRows) {
          userNames[row['id']! as String] = row['name']! as String;
        }
      }

      final records = <OrganizerBadgeRecord>[];
      final ticketIds = <String>{};
      final nonces = <String>{};
      for (final ticket in ticketRows) {
        final ticketId = ticket['id']! as String;
        final nonce = ticket['qr_nonce']! as String;
        final registration =
            registrationById[ticket['registration_id']! as String]!;
        final participantName = userNames[registration['user_id']! as String]
            ?.trim();
        if (participantName == null || participantName.isEmpty) {
          throw const OrganizerCrudFailure(
            'تعذر إصدار الشارات: يوجد تسجيل بلا اسم مشارك محلي.',
          );
        }
        if (nonce.length < 8 ||
            nonce.length > 256 ||
            nonce.contains(RegExp(r'[\s<>]'))) {
          throw const OrganizerCrudFailure(
            'تعذر إصدار الشارات: يوجد رمز تذكرة غير صالح.',
          );
        }
        if (!ticketIds.add(ticketId) || !nonces.add(nonce)) {
          throw const OrganizerCrudFailure(
            'تعذر إصدار الشارات: بيانات التذاكر غير فريدة.',
          );
        }
        records.add(
          OrganizerBadgeRecord(
            participantName: participantName,
            ticketId: ticketId,
            qrNonce: nonce,
          ),
        );
      }
      records.sort(
        (a, b) => a.participantName.toLowerCase().compareTo(
          b.participantName.toLowerCase(),
        ),
      );
      return records;
    });
  }

  Future<List<OrganizerAttendanceRecord>> listAttendanceLog({
    required User actor,
    required String eventId,
  }) async {
    _requireOrganizer(actor);
    final event = await _requireOwnedEvent(actor, eventId);
    final sessions = await database.query(
      DatabaseConstants.sessions,
      columns: const ['id', 'title'],
      where: 'event_id = ?',
      whereArgs: [event.id],
    );
    if (sessions.isEmpty) return const <OrganizerAttendanceRecord>[];

    final attendanceRows = await _queryForIds(
      DatabaseConstants.attendance,
      'session_id',
      sessions.map((row) => row['id']! as String),
      columns: const ['id', 'ticket_id', 'session_id', 'checked_in_at'],
      orderBy: 'checked_in_at DESC, id ASC',
    );
    if (attendanceRows.isEmpty) return const <OrganizerAttendanceRecord>[];
    final ticketIds = attendanceRows
        .map((row) => row['ticket_id']! as String)
        .toSet();
    final ticketRows = await _queryForIds(
      DatabaseConstants.tickets,
      'id',
      ticketIds,
      columns: const ['id', 'registration_id'],
    );
    final ticketById = {
      for (final row in ticketRows) row['id']! as String: row,
    };
    final registrationIds = ticketRows
        .map((row) => row['registration_id']! as String)
        .toSet();
    final registrationRows = await _queryForIds(
      DatabaseConstants.registrations,
      'id',
      registrationIds,
      columns: const ['id', 'event_id', 'user_id'],
    );
    final registrationsById = {
      for (final row in registrationRows)
        if (row['event_id'] == event.id) row['id']! as String: row,
    };
    final userIds = registrationsById.values
        .map((row) => row['user_id']! as String)
        .toSet();
    final userRows = await _queryForIds(
      DatabaseConstants.users,
      'id',
      userIds,
      columns: const ['id', 'name', 'email'],
    );
    final usersById = {for (final row in userRows) row['id']! as String: row};
    final attendanceBySessionId = <String, List<Map<String, Object?>>>{};
    for (final row in attendanceRows) {
      (attendanceBySessionId[row['session_id']! as String] ??= []).add(row);
    }

    final records = <OrganizerAttendanceRecord>[];
    for (final session in sessions) {
      final sessionId = session['id']! as String;
      for (final attendance in attendanceBySessionId[sessionId] ?? const []) {
        final ticketId = attendance['ticket_id']! as String;
        final ticket = ticketById[ticketId];
        final registration = ticket == null
            ? null
            : registrationsById[ticket['registration_id']! as String];
        final user = registration == null
            ? null
            : usersById[registration['user_id']! as String];
        if (user == null) continue;
        records.add(
          OrganizerAttendanceRecord(
            userName: user['name']! as String,
            email: user['email']! as String,
            eventId: event.id,
            eventTitle: event.title,
            sessionId: sessionId,
            sessionTitle: session['title']! as String,
            checkedInAt: DateTime.parse(attendance['checked_in_at']! as String),
            ticketId: ticketId,
          ),
        );
      }
    }
    return records;
  }

  Future<List<Map<String, Object?>>> _queryForIds(
    String table,
    String column,
    Iterable<String> ids, {
    List<String>? columns,
    String? orderBy,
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
          orderBy: orderBy,
        ),
      );
    }
    return rows;
  }

  Future<void> _enqueue(
    Transaction tx,
    User actor, {
    required String entityType,
    required String entityId,
    required SyncOperationType operation,
    required Map<String, Object?> payload,
  }) => _syncQueue.enqueueInTransaction(
    tx,
    ownerUid: actor.id,
    entityType: entityType,
    entityId: entityId,
    operation: operation,
    payload: payload,
  );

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
    if (event.title.trim().length > 200 || event.description.length > 5000) {
      throw const OrganizerCrudFailure(
        'اسم الفعالية أو وصفها أطول من الحد المسموح.',
      );
    }
    if (event.location.trim().isEmpty) {
      throw const OrganizerCrudFailure('موقع الفعالية مطلوب.');
    }
    if (event.location.trim().length > 500) {
      throw const OrganizerCrudFailure('العنوان التفصيلي أطول من المسموح.');
    }
    if (event.capacity <= 0) {
      throw const OrganizerCrudFailure('السعة يجب أن تكون أكبر من صفر.');
    }
    if (event.organizingEntity.trim().length > 200 ||
        event.purpose.trim().length > 2000 ||
        event.targetAudience.trim().length > 300 ||
        event.country.trim().length > 100 ||
        event.city.trim().length > 100) {
      throw const OrganizerCrudFailure(
        'أحد حقول معلومات الفعالية أطول من المسموح.',
      );
    }
    if (!_validTextItems(event.objectives, maxItems: 10, maxLength: 500)) {
      throw const OrganizerCrudFailure(
        'أدخل حتى 10 أهداف، على ألا يتجاوز كل هدف 500 حرف.',
      );
    }
    if (!_validTextItems(event.tracks, maxItems: 20, maxLength: 120)) {
      throw const OrganizerCrudFailure(
        'أدخل حتى 20 محوراً، على ألا يتجاوز كل محور 120 حرفاً.',
      );
    }
    final latitude = event.latitude;
    final longitude = event.longitude;
    if ((latitude == null) != (longitude == null)) {
      throw const OrganizerCrudFailure('يجب إدخال خط العرض وخط الطول معاً.');
    }
    if (latitude != null &&
        (longitude == null ||
            latitude < -90 ||
            latitude > 90 ||
            longitude < -180 ||
            longitude > 180)) {
      throw const OrganizerCrudFailure('إحداثيات GPS خارج النطاق الصحيح.');
    }
    if (event.roomCount <= 0) {
      throw const OrganizerCrudFailure('عدد القاعات يجب أن يكون أكبر من صفر.');
    }
    if (event.eventType.trim().isEmpty) {
      throw const OrganizerCrudFailure('نوع الفعالية مطلوب.');
    }
    const eventTypes = {
      'conference',
      'workshop',
      'exhibition',
      'meetup',
      'training',
    };
    if (!eventTypes.contains(event.eventType)) {
      throw const OrganizerCrudFailure('نوع الفعالية غير صالح.');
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
        columns: const ['capacity'],
        where: 'id = ? AND event_id = ?',
        whereArgs: [session.roomId, event.id],
        limit: 1,
      );
      if (rooms.isEmpty)
        throw const OrganizerCrudFailure('القاعة لا تتبع هذه الفعالية.');
      if (session.maxAttendees != null &&
          session.maxAttendees! > (rooms.first['capacity']! as int)) {
        throw const OrganizerCrudFailure(
          'سعة الجلسة لا يمكن أن تتجاوز سعة القاعة.',
        );
      }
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

  bool _validTextItems(
    List<String> values, {
    required int maxItems,
    required int maxLength,
  }) =>
      values.length <= maxItems &&
      values.every((value) {
        final normalized = value.trim();
        return normalized.isNotEmpty && normalized.length <= maxLength;
      });
}
