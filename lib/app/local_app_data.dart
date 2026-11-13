import 'dart:convert';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../core/database/database_constants.dart';
import '../core/database/local_database.dart';
import '../core/database/sqflite_local_database.dart';
import '../core/sync/sync_apply_service.dart';
import '../core/sync/sync_manager.dart';
import '../core/sync/sync_operation.dart';
import '../core/sync/sync_queue_repository.dart';
import '../features/admin/domain/admin_management_service.dart';
import '../features/attendance/data/repositories/attendance_repository_impl.dart';
import '../features/auth/data/repositories/auth_repository_impl.dart';
import '../features/auth/data/models/user_model.dart';
import '../features/auth/domain/entities/user.dart';
import '../features/contacts/data/repositories/business_contact_repository_impl.dart';
import '../features/events/data/models/event_model.dart';
import '../features/events/data/models/registration_model.dart';
import '../features/events/data/repositories/event_repository_impl.dart';
import '../features/events/data/repositories/registration_repository_impl.dart';
import '../features/events/domain/entities/event.dart';
import '../features/events/domain/registration_policy.dart';
import '../features/program/data/models/session_model.dart';
import '../features/program/data/models/saved_session_model.dart';
import '../features/program/data/repositories/saved_session_repository_impl.dart';
import '../features/program/data/repositories/session_repository_impl.dart';
import '../features/program/domain/entities/session.dart';
import '../features/program/domain/entities/saved_session.dart';
import '../features/ratings/data/models/session_rating_model.dart';
import '../features/ratings/data/repositories/session_rating_repository_impl.dart';
import '../features/ratings/domain/session_rating_failure.dart';
import '../features/recommendations/domain/recommendation_engine.dart';
import '../features/organizer/domain/organizer_management_service.dart';
import '../features/organizer/domain/organizer_report_service.dart';
import '../features/reports/data/services/report_export_service.dart';
import '../features/reports/domain/local_reports_service.dart';
import '../features/tickets/data/models/ticket_model.dart';
import '../features/tickets/data/repositories/ticket_repository_impl.dart';
import '../features/tickets/data/services/ticket_pdf_service.dart';

final class ParticipantAttendanceRecord {
  const ParticipantAttendanceRecord({
    required this.eventTitle,
    required this.sessionTitle,
    required this.checkedInAt,
  });

  final String eventTitle;
  final String sessionTitle;
  final DateTime checkedInAt;
}

final class SessionRatingStatus {
  const SessionRatingStatus({required this.hasAttended, this.rating});

  final bool hasAttended;
  final SessionRatingModel? rating;

  bool get canRate => hasAttended && rating == null;
}

final class LocalAppData {
  LocalAppData._(
    this.database, {
    required String scopeUid,
    RemoteSyncAdapter? remoteAdapter,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       auth = AuthRepositoryImpl(database),
       events = EventRepositoryImpl(database),
       registrations = RegistrationRepositoryImpl(database),
       tickets = TicketRepositoryImpl(database),
       ticketPdf = TicketPdfService(),
       sessions = SessionRepositoryImpl(database),
       savedSessions = SavedSessionRepositoryImpl(database),
       contacts = BusinessContactRepositoryImpl(
         database,
         localOwnerId: scopeUid,
       ),
       attendance = AttendanceRepositoryImpl(database),
       ratings = SessionRatingRepositoryImpl(database),
       syncQueue = SyncQueueRepository(database),
       syncManager = SyncManager(
         SyncQueueRepository(database),
         remote: remoteAdapter ?? const DisabledRemoteSyncAdapter(),
         restoreService: SyncApplyService(database),
       ),
       adminManagement = AdminManagementService(database),
       organizerManagement = OrganizerManagementService(database),
       localReports = LocalReportsService(database),
       reportExport = ReportExportService(),
       organizerReports = OrganizerReportService(
         OrganizerManagementService(database),
       );

  LocalAppData.testing(
    LocalDatabase database, {
    String scopeUid = 'local-test-owner',
    RemoteSyncAdapter? remoteAdapter,
    DateTime Function()? clock,
  }) : this._(
         database,
         scopeUid: scopeUid,
         remoteAdapter: remoteAdapter,
         clock: clock,
       );

  final LocalDatabase database;
  final DateTime Function() _clock;
  final AuthRepositoryImpl auth;
  final EventRepositoryImpl events;
  final RegistrationRepositoryImpl registrations;
  final TicketRepositoryImpl tickets;
  final TicketPdfService ticketPdf;
  final SessionRepositoryImpl sessions;
  final SavedSessionRepositoryImpl savedSessions;
  final BusinessContactRepositoryImpl contacts;
  final AttendanceRepositoryImpl attendance;
  final SessionRatingRepositoryImpl ratings;
  final SyncQueueRepository syncQueue;
  final SyncManager syncManager;
  final AdminManagementService adminManagement;
  final OrganizerManagementService organizerManagement;
  final LocalReportsService localReports;
  final ReportExportService reportExport;
  final OrganizerReportService organizerReports;

  Future<User?> findUserById(String userId) async {
    final row = await database.findById(DatabaseConstants.users, userId);
    return row == null ? null : UserModel.fromMap(row);
  }

  Future<User?> findUserByEmail(String email) => auth.findByEmail(email.trim());

  /// يفتح مخزناً محلياً معزولاً عن بقية نطاقات المستخدمين.
  ///
  /// عند غياب `scopeUid` يُستخدم نطاق guest. لا تُزرع بيانات العرض إلا إذا
  /// طلب المستدعي ذلك صراحة عبر `seedDemo: true`.
  static Future<LocalAppData> open({
    String? scopeUid,
    bool seedDemo = false,
    RemoteSyncAdapter? remoteAdapter,
  }) async {
    final data = LocalAppData._(
      SqfliteLocalDatabase(
        databaseName: SqfliteLocalDatabase.databaseNameForScope(scopeUid),
      ),
      scopeUid: scopeUid ?? '',
      remoteAdapter: remoteAdapter,
    );
    await data.database.open();
    if (seedDemo) await data._seedIfEmpty();
    return data;
  }

  Future<List<Event>> listEvents({String? organizerId}) =>
      events.list(organizerId: organizerId);

  Future<int> activeRegistrationCount(String eventId) => database.transaction(
    (transaction) async =>
        Sqflite.firstIntValue(
          await transaction.rawQuery(
            '''SELECT COUNT(*) FROM ${DatabaseConstants.registrations} r
               INNER JOIN ${DatabaseConstants.tickets} t ON t.registration_id = r.id
               WHERE r.event_id = ? AND t.status != 'cancelled' ''',
            [eventId],
          ),
        ) ??
        0,
  );

  /// Caches only the public projection; never creates a sync outbox write.
  /// A complete successful server listing also marks removed publications as
  /// hidden while retaining event rows required by existing tickets.
  Future<void> cachePublicEvents(List<Event> values) async {
    final publicEvents = values
        .where((event) => event.isPublicCatalogEvent && event.isPublished)
        .toList(growable: false);
    final publishedIds = publicEvents.map((event) => event.id).toSet();
    await database.transaction((tx) async {
      final catalogUser = await tx.query(
        DatabaseConstants.users,
        where: 'id = ?',
        whereArgs: [Event.publicCatalogOrganizerId],
        limit: 1,
      );
      if (catalogUser.isEmpty) {
        await tx.insert(DatabaseConstants.users, {
          'id': Event.publicCatalogOrganizerId,
          'name': 'كتالوج الفعاليات',
          'email': 'public-event-catalog@local.invalid',
          'role': 'organizer',
          'phone': '',
          'created_at': DateTime.now().toUtc().toIso8601String(),
        });
      }

      final cachedRows = await tx.query(
        DatabaseConstants.events,
        where: 'organizer_id = ?',
        whereArgs: [Event.publicCatalogOrganizerId],
      );
      for (final row in cachedRows) {
        final id = row['id']! as String;
        if (!publishedIds.contains(id)) {
          await tx.update(
            DatabaseConstants.events,
            {'is_published': 0},
            where: 'id = ?',
            whereArgs: [id],
          );
        }
      }

      for (final event in publicEvents) {
        final existing = await tx.query(
          DatabaseConstants.events,
          where: 'id = ?',
          whereArgs: [event.id],
          limit: 1,
        );
        if (existing.isNotEmpty &&
            existing.first['organizer_id'] != Event.publicCatalogOrganizerId) {
          // Never overwrite a locally owned event with a public projection.
          continue;
        }
        final values = EventModel.fromEntity(event.copyWith(isPublished: true))
            .toMap();
        if (existing.isEmpty) {
          await tx.insert(DatabaseConstants.events, values);
        } else {
          await tx.update(
            DatabaseConstants.events,
            values,
            where: 'id = ?',
            whereArgs: [event.id],
          );
        }
      }
    });
  }

  Future<void> updateCachedPublicEventCount({
    required String eventId,
    required int registeredCount,
  }) async {
    if (registeredCount < 0) throw ArgumentError.value(registeredCount);
    await database.update(
      DatabaseConstants.events,
      {'registered_count': registeredCount},
      where: 'id = ? AND organizer_id = ?',
      whereArgs: [eventId, Event.publicCatalogOrganizerId],
    );
  }

  Future<void> setEventPublished({
    required String eventId,
    required String ownerUid,
    required bool published,
  }) => database.transaction((tx) async {
    final rows = await tx.query(
      DatabaseConstants.events,
      where: 'id = ? AND organizer_id = ?',
      whereArgs: [eventId, ownerUid],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('الفعالية غير مملوكة لهذا الحساب.');
    final values = {'is_published': published ? 1 : 0};
    await tx.update(
      DatabaseConstants.events,
      values,
      where: 'id = ?',
      whereArgs: [eventId],
    );
    final updated = {...rows.first, ...values};
    await syncQueue.enqueueInTransaction(
      tx,
      ownerUid: ownerUid,
      entityType: 'event',
      entityId: eventId,
      operation: SyncOperationType.update,
      payload: EventModel.fromMap(updated).toMap(),
    );
  });

  Future<List<Session>> listSessions(String eventId) =>
      sessions.listByEvent(eventId);

  Future<SessionRatingStatus> sessionRatingStatus({
    required String userId,
    required String sessionId,
  }) async {
    final rating = await ratings.findForUser(userId, sessionId);
    final sessions = await database.query(
      DatabaseConstants.sessions,
      where: 'id = ?',
      whereArgs: [sessionId],
      limit: 1,
    );
    if (sessions.isEmpty) {
      return SessionRatingStatus(hasAttended: false, rating: rating);
    }
    final registrations = await database.query(
      DatabaseConstants.registrations,
      where: 'event_id = ? AND user_id = ?',
      whereArgs: [sessions.first['event_id'], userId],
    );
    for (final registration in registrations) {
      final tickets = await database.query(
        DatabaseConstants.tickets,
        where: 'registration_id = ?',
        whereArgs: [registration['id']],
        limit: 1,
      );
      if (tickets.isEmpty) continue;
      final attendance = await database.query(
        DatabaseConstants.attendance,
        where: 'ticket_id = ? AND session_id = ?',
        whereArgs: [tickets.first['id'], sessionId],
        limit: 1,
      );
      if (attendance.isNotEmpty) {
        return SessionRatingStatus(hasAttended: true, rating: rating);
      }
    }
    return SessionRatingStatus(hasAttended: false, rating: rating);
  }

  Future<TicketModel?> currentTicket(String userId) async {
    final rows = await database.query(
      DatabaseConstants.registrations,
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'created_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return tickets.findByRegistration(rows.first['id']! as String);
  }

  Future<Event?> eventForTicket(TicketModel ticket) async {
    final registration = await database.findById(
      DatabaseConstants.registrations,
      ticket.registrationId,
    );
    if (registration == null) return null;
    return events.findById(registration['event_id']! as String);
  }

  Future<List<TicketModel>> currentTickets(String userId) async {
    final rows = await database.query(
      DatabaseConstants.registrations,
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'created_at DESC',
    );
    final result = <TicketModel>[];
    for (final row in rows) {
      final ticket = await tickets.findByRegistration(row['id']! as String);
      if (ticket != null) result.add(ticket);
    }
    return result;
  }

  Future<List<ParticipantAttendanceRecord>> currentAttendance(
    String userId,
  ) async {
    final registrations = await database.query(
      DatabaseConstants.registrations,
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    final records = <ParticipantAttendanceRecord>[];
    for (final registration in registrations) {
      final ticketsRows = await database.query(
        DatabaseConstants.tickets,
        where: 'registration_id = ?',
        whereArgs: [registration['id']],
        limit: 1,
      );
      if (ticketsRows.isEmpty) continue;
      final attendanceRows = await database.query(
        DatabaseConstants.attendance,
        where: 'ticket_id = ?',
        whereArgs: [ticketsRows.first['id']],
        orderBy: 'checked_in_at DESC',
      );
      final event = await events.findById(registration['event_id']! as String);
      if (event == null) continue;
      for (final attendance in attendanceRows) {
        final session = await database.findById(
          DatabaseConstants.sessions,
          attendance['session_id']! as String,
        );
        if (session == null) continue;
        records.add(
          ParticipantAttendanceRecord(
            eventTitle: event.title,
            sessionTitle: session['title']! as String,
            checkedInAt: DateTime.parse(attendance['checked_in_at']! as String),
          ),
        );
      }
    }
    return records;
  }

  /// ينشئ التسجيل والتذكرة داخل معاملة واحدة حتى لا يبقى سجل نصف مكتمل.
  Future<TicketModel> registerForEvent({
    required String eventId,
    required String userId,
    String? qrNonce,
    bool remoteConfirmed = false,
  }) async {
    final existing = await registrations.findForUser(eventId, userId);
    final existingTicket = existing == null
        ? null
        : await tickets.findByRegistration(existing.id);
    if (existingTicket != null && existingTicket.status != 'cancelled') {
      return existingTicket;
    }
    final now = DateTime.now().toUtc();
    return database.transaction((tx) async {
      final eventRows = await tx.query(
        DatabaseConstants.events,
        where: 'id = ?',
        whereArgs: [eventId],
        limit: 1,
      );
      if (eventRows.isEmpty) throw StateError('الفعالية غير موجودة محلياً.');
      final event = eventRows.first;
      if (!remoteConfirmed) {
        final publicRegistrationEnabled =
            ((event['public_registration_enabled'] as num?)?.toInt() ?? 1) != 0;
        if (!publicRegistrationEnabled) {
          throw StateError('التسجيل العام مغلق لهذه الفعالية.');
        }
        final startsAt = DateTime.parse(event['starts_at']! as String);
        final closesAt = event['registration_closes_at'] as String?;
        final registrationOpen = RegistrationPolicy.isOpen(
          status: event['status']! as String,
          publicRegistrationEnabled: publicRegistrationEnabled,
          startsAt: startsAt,
          closesAt: closesAt == null ? null : DateTime.parse(closesAt),
          now: now,
        );
        if (!registrationOpen) throw StateError('التسجيل مغلق لهذه الفعالية.');
        final count =
            Sqflite.firstIntValue(
              await tx.rawQuery(
                '''SELECT COUNT(*) FROM ${DatabaseConstants.registrations} r
                   INNER JOIN ${DatabaseConstants.tickets} t ON t.registration_id = r.id
                   WHERE r.event_id = ? AND t.status != 'cancelled' ''',
                [eventId],
              ),
            ) ??
            0;
        if (count >= (event['capacity']! as int)) {
          throw StateError('اكتملت سعة الفعالية.');
        }
      }
      final registration = RegistrationModel(
        id: 'registration-$eventId-$userId',
        eventId: eventId,
        userId: userId,
        createdAt: now,
      );
      if (existing != null) {
        await tx.update(
          DatabaseConstants.registrations,
          {'created_at': now.toIso8601String()},
          where: 'id = ?',
          whereArgs: [existing.id],
        );
      } else {
        await tx.insert(DatabaseConstants.registrations, registration.toMap());
      }
      final random = Random.secure();
      final nonce =
          qrNonce ??
          base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256)));
      final ticket = TicketModel(
        id: 'ticket-${registration.id}',
        registrationId: registration.id,
        qrNonce: nonce,
        issuedAt: now,
        status: 'issued',
      );
      if (existingTicket != null) {
        await tx.update(
          DatabaseConstants.tickets,
          {
            'qr_nonce': ticket.qrNonce,
            'issued_at': now.toIso8601String(),
            'status': 'issued',
          },
          where: 'id = ?',
          whereArgs: [existingTicket.id],
        );
      } else {
        await tx.insert(DatabaseConstants.tickets, ticket.toMap());
      }

      await syncQueue.enqueueInTransaction(
        tx,
        ownerUid: userId,
        entityType: 'registration',
        entityId: registration.id,
        operation: existing == null
            ? SyncOperationType.create
            : SyncOperationType.update,
        payload: {
          'id': registration.id,
          'event_id': eventId,
          'user_id': userId,
          'created_at': now.toIso8601String(),
          'public_event_snapshot': _publicEventSnapshot(
            event,
            ownerUid: userId,
          ),
        },
      );
      await syncQueue.enqueueInTransaction(
        tx,
        ownerUid: userId,
        entityType: 'ticket',
        entityId: ticket.id,
        operation: existingTicket == null
            ? SyncOperationType.create
            : SyncOperationType.update,
        payload: {
          ...ticket.toMap(),
          'public_event_snapshot': _publicEventSnapshot(
            event,
            ownerUid: userId,
          ),
        },
      );
      return ticket;
    });
  }

  /// Materializes a Firestore-confirmed reservation into this UID's private cache.
  /// This deliberately bypasses local capacity checks: the remote transaction
  /// has already secured the seat globally.
  Future<TicketModel> restorePublicRegistration({
    required String eventId,
    required String userId,
    required String qrNonce,
    required DateTime createdAt,
  }) async {
    if (qrNonce.trim().isEmpty) {
      throw StateError('لا يحتوي الحجز السحابي على رمز تذكرة صالح.');
    }
    final registrationId = 'registration-$eventId-$userId';
    final ticketId = 'ticket-$registrationId';
    final now = createdAt.toUtc();
    return database.transaction((tx) async {
      final eventRows = await tx.query(
        DatabaseConstants.events,
        where: 'id = ? AND organizer_id = ?',
        whereArgs: [eventId, Event.publicCatalogOrganizerId],
        limit: 1,
      );
      if (eventRows.isEmpty) {
        throw StateError('لم يتم تخزين الفعالية العامة محلياً بعد.');
      }
      final existingTickets = await tx.query(
        DatabaseConstants.tickets,
        where: 'registration_id = ?',
        whereArgs: [registrationId],
        limit: 1,
      );
      if (existingTickets.isNotEmpty &&
          existingTickets.first['status'] != 'cancelled') {
        return TicketModel.fromMap(existingTickets.first);
      }

      final registration = RegistrationModel(
        id: registrationId,
        eventId: eventId,
        userId: userId,
        createdAt: now,
      );
      final existingRegistration = await tx.query(
        DatabaseConstants.registrations,
        where: 'id = ?',
        whereArgs: [registrationId],
        limit: 1,
      );
      if (existingRegistration.isEmpty) {
        await tx.insert(DatabaseConstants.registrations, registration.toMap());
      } else {
        await tx.update(
          DatabaseConstants.registrations,
          registration.toMap()..remove('id'),
          where: 'id = ?',
          whereArgs: [registrationId],
        );
      }
      final ticket = TicketModel(
        id: ticketId,
        registrationId: registrationId,
        qrNonce: qrNonce,
        issuedAt: now,
        status: 'issued',
      );
      if (existingTickets.isEmpty) {
        await tx.insert(DatabaseConstants.tickets, ticket.toMap());
      } else {
        await tx.update(
          DatabaseConstants.tickets,
          ticket.toMap()..remove('id'),
          where: 'id = ?',
          whereArgs: [ticketId],
        );
      }
      await syncQueue.enqueueInTransaction(
        tx,
        ownerUid: userId,
        entityType: 'registration',
        entityId: registrationId,
        operation: existingRegistration.isEmpty
            ? SyncOperationType.create
            : SyncOperationType.update,
        payload: {
          ...registration.toMap(),
          'public_event_snapshot': _publicEventSnapshot(
            eventRows.first,
            ownerUid: userId,
          ),
        },
      );
      await syncQueue.enqueueInTransaction(
        tx,
        ownerUid: userId,
        entityType: 'ticket',
        entityId: ticketId,
        operation: existingTickets.isEmpty
            ? SyncOperationType.create
            : SyncOperationType.update,
        payload: {
          ...ticket.toMap(),
          'public_event_snapshot': _publicEventSnapshot(
            eventRows.first,
            ownerUid: userId,
          ),
        },
      );
      return ticket;
    });
  }

  Future<void> cancelRegistration({
    required String eventId,
    required String userId,
  }) async {
    await database.transaction((tx) async {
      final registrations = await tx.query(
        DatabaseConstants.registrations,
        where: 'event_id = ? AND user_id = ?',
        whereArgs: [eventId, userId],
        limit: 1,
      );
      if (registrations.isEmpty) {
        throw StateError('لا يوجد تسجيل لهذا المستخدم.');
      }
      final registrationId = registrations.first['id']! as String;
      final ticketsRows = await tx.query(
        DatabaseConstants.tickets,
        where: 'registration_id = ?',
        whereArgs: [registrationId],
        limit: 1,
      );
      if (ticketsRows.isEmpty) throw StateError('التذكرة غير موجودة.');
      final eventRows = await tx.query(
        DatabaseConstants.events,
        where: 'id = ?',
        whereArgs: [eventId],
        limit: 1,
      );
      if (eventRows.isEmpty) throw StateError('الفعالية غير موجودة محلياً.');
      final ticketId = ticketsRows.first['id']! as String;
      final attendance = await tx.query(
        DatabaseConstants.attendance,
        where: 'ticket_id = ?',
        whereArgs: [ticketId],
        limit: 1,
      );
      if (attendance.isNotEmpty) {
        throw StateError('لا يمكن إلغاء تسجيل تم استخدام تذكرته للحضور.');
      }
      await tx.update(
        DatabaseConstants.tickets,
        {'status': 'cancelled'},
        where: 'id = ?',
        whereArgs: [ticketId],
      );
      await syncQueue.enqueueInTransaction(
        tx,
        ownerUid: userId,
        entityType: 'ticket',
        entityId: ticketId,
        operation: SyncOperationType.update,
        payload: {
          ...ticketsRows.first,
          'status': 'cancelled',
          'public_event_snapshot': _publicEventSnapshot(
            eventRows.first,
            ownerUid: userId,
          ),
        },
      );
    });
  }

  /// Performs the local attendance guard before releasing a cloud seat.
  /// [cancelRegistration] repeats the check in its write transaction.
  Future<void> validateCanCancelRegistration({
    required String eventId,
    required String userId,
  }) async {
    final registration = await registrations.findForUser(eventId, userId);
    if (registration == null) throw StateError('لا يوجد تسجيل لهذا المستخدم.');
    final ticket = await tickets.findByRegistration(registration.id);
    if (ticket == null) throw StateError('التذكرة غير موجودة.');
    final attendance = await database.query(
      DatabaseConstants.attendance,
      where: 'ticket_id = ?',
      whereArgs: [ticket.id],
      limit: 1,
    );
    if (attendance.isNotEmpty || ticket.status == 'used') {
      throw StateError('لا يمكن إلغاء تسجيل تم استخدام تذكرته للحضور.');
    }
  }

  Future<void> saveSessionForUser({
    required String userId,
    required String sessionId,
  }) async {
    final saved = SavedSession(
      id: 'saved-$userId-$sessionId',
      userId: userId,
      sessionId: sessionId,
      savedAt: DateTime.now().toUtc(),
    );
    await database.transaction((tx) async {
      final existing = await tx.query(
        DatabaseConstants.savedSessions,
        where: 'user_id = ? AND session_id = ?',
        whereArgs: [userId, sessionId],
        limit: 1,
      );
      if (existing.isNotEmpty) return;
      await tx.insert(
        DatabaseConstants.savedSessions,
        SavedSessionModel.fromEntity(saved).toMap(),
      );
      await syncQueue.enqueueInTransaction(
        tx,
        ownerUid: userId,
        entityType: 'saved_session',
        entityId: saved.id,
        operation: SyncOperationType.create,
        payload: {
          ...SavedSessionModel.fromEntity(saved).toMap(),
          ...await _publicSnapshotsForSession(tx, sessionId, ownerUid: userId),
        },
      );
    });
  }

  Future<bool> isSessionSavedForUser({
    required String userId,
    required String sessionId,
  }) async {
    return savedSessions.isSaved(userId, sessionId);
  }

  Future<void> removeSavedSessionForUser({
    required String userId,
    required String sessionId,
  }) async {
    final id = 'saved-$userId-$sessionId';
    await database.transaction((tx) async {
      final deleted = await tx.delete(
        DatabaseConstants.savedSessions,
        where: 'user_id = ? AND session_id = ?',
        whereArgs: [userId, sessionId],
      );
      if (deleted == 0) return;
      await syncQueue.enqueueInTransaction(
        tx,
        ownerUid: userId,
        entityType: 'saved_session',
        entityId: id,
        operation: SyncOperationType.delete,
        payload: {'id': id, 'user_id': userId, 'session_id': sessionId},
      );
    });
  }

  Future<List<Session>> recommendationsForUser(String userId) async {
    final sessions = (await database.query(
      DatabaseConstants.sessions,
      orderBy: 'starts_at ASC',
    )).map(SessionModel.fromMap).toList();
    final sessionsById = {for (final session in sessions) session.id: session};
    final now = _clock().toUtc();
    final savedRows = await savedSessions.listForUser(userId);
    // Ratings are read only from this already-open, user-scoped SQLite file.
    // A rating is eligible only when a same-event registration's ticket has a
    // matching attendance row and the rating was recorded after attendance and
    // session end. No remote request or outbox write is made for these profiles.
    final participantRows = await database.query(
      DatabaseConstants.users,
      columns: ['id'],
      where: 'role = ?',
      whereArgs: ['participant'],
    );
    final participantIds =
        participantRows.map((row) => row['id']! as String).toSet()..add(userId);

    final registrationUserIds = <String, String>{};
    final registrationEventIds = <String, String>{};
    for (final row in await database.query(
      DatabaseConstants.registrations,
      columns: ['id', 'user_id', 'event_id'],
    )) {
      final registrationId = row['id']! as String;
      registrationUserIds[registrationId] = row['user_id']! as String;
      registrationEventIds[registrationId] = row['event_id']! as String;
    }
    final registrationIdByTicket = <String, String>{};
    for (final row in await database.query(
      DatabaseConstants.tickets,
      columns: ['id', 'registration_id'],
    )) {
      registrationIdByTicket[row['id']! as String] =
          row['registration_id']! as String;
    }
    final attendanceTimesByUserAndSession = <String, Map<String, DateTime>>{};
    for (final row in await database.query(
      DatabaseConstants.attendance,
      columns: ['ticket_id', 'session_id', 'checked_in_at'],
    )) {
      final registrationId =
          registrationIdByTicket[row['ticket_id']! as String];
      if (registrationId == null) continue;
      final sessionId = row['session_id']! as String;
      final session = sessionsById[sessionId];
      final userIdForAttendance = registrationUserIds[registrationId];
      final registrationEventId = registrationEventIds[registrationId];
      final checkedInAt = DateTime.tryParse(row['checked_in_at']! as String);
      if (session == null ||
          userIdForAttendance == null ||
          registrationEventId != session.eventId ||
          checkedInAt == null) {
        continue;
      }
      attendanceTimesByUserAndSession.putIfAbsent(
        userIdForAttendance,
        () => {},
      )[sessionId] = checkedInAt
          .toUtc();
    }

    final ratingsByUser = <String, Map<String, double>>{};
    final eligibleRatedSessionIdsByUser = <String, Set<String>>{};
    for (final row in await database.query(
      DatabaseConstants.sessionRatings,
      columns: ['user_id', 'session_id', 'stars', 'rated_at'],
    )) {
      final ratingUserId = row['user_id']! as String;
      if (!participantIds.contains(ratingUserId)) continue;
      final sessionId = row['session_id']! as String;
      final session = sessionsById[sessionId];
      final ratedAt = DateTime.tryParse(row['rated_at']! as String)?.toUtc();
      final checkedInAt =
          attendanceTimesByUserAndSession[ratingUserId]?[sessionId];
      if (session == null ||
          !session.endsAt.toUtc().isBefore(now) ||
          ratedAt == null ||
          !ratedAt.isAfter(session.endsAt.toUtc()) ||
          ratedAt.isAfter(now) ||
          checkedInAt == null ||
          !ratedAt.isAfter(checkedInAt)) {
        continue;
      }
      ratingsByUser.putIfAbsent(ratingUserId, () => {})[sessionId] =
          (row['stars']! as num).toDouble();
      eligibleRatedSessionIdsByUser
          .putIfAbsent(ratingUserId, () => {})
          .add(sessionId);
    }
    final localEvents = await events.list();
    final eventsById = {for (final event in localEvents) event.id: event};
    final topicsBySession = <String, Set<String>>{};
    for (final session in sessions) {
      final event = eventsById[session.eventId];
      topicsBySession[session.id] = {
        session.title,
        session.description,
        if (event != null) ...[
          event.title,
          event.description,
          event.purpose,
          event.targetAudience,
          ...event.objectives,
          ...event.tracks,
        ],
      }.where((topic) => topic.trim().isNotEmpty).toSet();
    }
    return RecommendationEngine.rank(
      sessions: sessions,
      userId: userId,
      ratingsByUser: ratingsByUser,
      eligibleRatedSessionIdsByUser: eligibleRatedSessionIdsByUser,
      savedSessionIds: savedRows.map((saved) => saved.sessionId).toSet(),
      topicsBySession: topicsBySession,
      now: now,
    );
  }

  /// لا يُقبل التقييم إلا إذا كان للمشارك حضور مرتبطاً بتذكرته في الجلسة.
  Future<void> rateSession({
    required String userId,
    required String sessionId,
    required int stars,
  }) async {
    if (stars < 1 || stars > 5)
      throw const SessionRatingFailure('اختر تقييماً من نجمة إلى خمس نجوم.');
    await database.transaction((tx) async {
      final sessionRows = await tx.query(
        DatabaseConstants.sessions,
        where: 'id = ?',
        whereArgs: [sessionId],
        limit: 1,
      );
      if (sessionRows.isEmpty)
        throw const SessionRatingFailure('الجلسة غير موجودة محلياً.');
      final eventId = sessionRows.first['event_id']! as String;
      final registrations = await tx.query(
        DatabaseConstants.registrations,
        where: 'event_id = ? AND user_id = ?',
        whereArgs: [eventId, userId],
      );
      var attended = false;
      for (final registration in registrations) {
        final ticketRows = await tx.query(
          DatabaseConstants.tickets,
          where: 'registration_id = ?',
          whereArgs: [registration['id']],
          limit: 1,
        );
        if (ticketRows.isEmpty) continue;
        final attendanceRows = await tx.query(
          DatabaseConstants.attendance,
          where: 'ticket_id = ? AND session_id = ?',
          whereArgs: [ticketRows.first['id'], sessionId],
          limit: 1,
        );
        if (attendanceRows.isNotEmpty) {
          attended = true;
          break;
        }
      }
      if (!attended)
        throw const SessionRatingFailure(
          'سجّل حضورك في الجلسة أولاً قبل التقييم.',
        );
      final existing = await tx.query(
        DatabaseConstants.sessionRatings,
        where: 'user_id = ? AND session_id = ?',
        whereArgs: [userId, sessionId],
        limit: 1,
      );
      if (existing.isNotEmpty)
        throw const SessionRatingFailure('سبق أن قيّمت هذه الجلسة.');
      final rating = SessionRatingModel(
        id: 'rating-$userId-$sessionId',
        userId: userId,
        sessionId: sessionId,
        stars: stars,
        ratedAt: _clock().toUtc(),
      );
      await tx.insert(DatabaseConstants.sessionRatings, rating.toMap());
      await syncQueue.enqueueInTransaction(
        tx,
        ownerUid: userId,
        entityType: 'rating',
        entityId: rating.id,
        operation: SyncOperationType.create,
        payload: {
          ...rating.toMap(),
          ...await _publicSnapshotsForSession(tx, sessionId, ownerUid: userId),
        },
      );
    });
  }

  Map<String, Object?> _publicEventSnapshot(
    Map<String, Object?> row, {
    required String ownerUid,
  }) => {
    'id': row['id'],
    'organizer_id': row['organizer_id'] == Event.publicCatalogOrganizerId
        ? Event.publicCatalogOrganizerId
        : row['organizer_id'] == ownerUid
        ? ownerUid
        : _publicOrganizerStubId(row['id']),
    'title': row['title'],
    'description': row['description'],
    'starts_at': row['starts_at'],
    'ends_at': row['ends_at'],
    'registration_closes_at': row['registration_closes_at'],
    'location': row['location'],
    'latitude': row['latitude'],
    'longitude': row['longitude'],
    'organizing_entity': row['organizing_entity'] ?? '',
    'purpose': row['purpose'] ?? '',
    'objectives_json': row['objectives_json'] ?? '[]',
    'target_audience': row['target_audience'] ?? '',
    'tracks_json': row['tracks_json'] ?? '[]',
    'country': row['country'] ?? '',
    'city': row['city'] ?? '',
    'capacity': row['capacity'],
    'event_type': row['event_type'],
    'room_count': row['room_count'],
    'qr_enabled': row['qr_enabled'],
    'public_registration_enabled': row['public_registration_enabled'],
    'registered_count': row['registered_count'] ?? 0,
    'is_published': row['is_published'] ?? 0,
    'status': row['status'],
    'created_at': row['created_at'],
  };

  String _publicOrganizerStubId(Object? eventId) {
    final encoded = base64Url
        .encode(utf8.encode('public-organizer:$eventId'))
        .replaceAll('=', '');
    return 'public-organizer-$encoded';
  }

  Future<Map<String, Object?>> _publicSnapshotsForSession(
    Transaction tx,
    String sessionId, {
    required String ownerUid,
  }) async {
    final sessions = await tx.query(
      DatabaseConstants.sessions,
      where: 'id = ?',
      whereArgs: [sessionId],
      limit: 1,
    );
    if (sessions.isEmpty) return const {};
    final session = sessions.first;
    final events = await tx.query(
      DatabaseConstants.events,
      where: 'id = ?',
      whereArgs: [session['event_id']],
      limit: 1,
    );
    if (events.isEmpty) return const {};

    final snapshots = <String, Object?>{
      'public_event_snapshot': _publicEventSnapshot(
        events.first,
        ownerUid: ownerUid,
      ),
      'public_session_snapshot': {
        'id': session['id'],
        'event_id': session['event_id'],
        'room_id': session['room_id'],
        'speaker_id': session['speaker_id'],
        'title': session['title'],
        'description': session['description'],
        'starts_at': session['starts_at'],
        'ends_at': session['ends_at'],
        'max_attendees': session['max_attendees'],
      },
    };
    final roomId = session['room_id'] as String?;
    if (roomId != null) {
      final rooms = await tx.query(
        DatabaseConstants.rooms,
        where: 'id = ?',
        whereArgs: [roomId],
        limit: 1,
      );
      if (rooms.isNotEmpty) {
        final room = rooms.first;
        snapshots['public_room_snapshot'] = {
          'id': room['id'],
          'event_id': room['event_id'],
          'name': room['name'],
          'capacity': room['capacity'],
        };
      }
    }
    final speakerId = session['speaker_id'] as String?;
    if (speakerId != null) {
      final speakers = await tx.query(
        DatabaseConstants.speakers,
        where: 'id = ?',
        whereArgs: [speakerId],
        limit: 1,
      );
      if (speakers.isNotEmpty) {
        final speaker = speakers.first;
        snapshots['public_speaker_snapshot'] = {
          'id': speaker['id'],
          'event_id': speaker['event_id'],
          'name': speaker['name'],
          'bio': speaker['bio'],
        };
      }
    }
    return snapshots;
  }

  Future<void> _seedIfEmpty() async {
    if ((await database.query(DatabaseConstants.events, limit: 1)).isNotEmpty)
      return;
    final now = DateTime.now().toUtc();
    await database.insert(DatabaseConstants.users, {
      'id': 'organizer-demo',
      'name': 'المنظم التجريبي',
      'email': 'organizer@example.test',
      'role': 'organizer',
      'created_at': now.toIso8601String(),
    });
    await database.insert(DatabaseConstants.users, {
      'id': 'participant-demo',
      'name': 'محمد مراد',
      'email': 'participant@example.test',
      'role': 'participant',
      'created_at': now.toIso8601String(),
    });
    final seeded = [
      EventModel(
        id: 'event-tech',
        organizerId: 'organizer-demo',
        title: 'ملتقى التقنية والابتكار',
        description: 'تجربة معرفية تجمع المهتمين والخبراء.',
        startsAt: now.add(const Duration(days: 30)),
        endsAt: now.add(const Duration(days: 30, hours: 8)),
        registrationClosesAt: now.add(const Duration(days: 28)),
        location: 'قاعة المؤتمرات الرئيسية',
        capacity: 500,
        status: 'active',
        createdAt: now,
      ),
      EventModel(
        id: 'event-entrepreneurship',
        organizerId: 'organizer-demo',
        title: 'يوم ريادة الأعمال',
        description: 'جلسات عملية حول بناء المنتجات والمشروعات.',
        startsAt: now.add(const Duration(days: 36)),
        endsAt: now.add(const Duration(days: 36, hours: 7)),
        location: 'مركز الابتكار الجامعي',
        capacity: 250,
        status: 'active',
        createdAt: now,
      ),
      EventModel(
        id: 'event-data',
        organizerId: 'organizer-demo',
        title: 'منتدى البيانات والذكاء الاصطناعي',
        description: 'حوارات تطبيقية في البيانات والذكاء الاصطناعي.',
        startsAt: now.add(const Duration(days: 45)),
        endsAt: now.add(const Duration(days: 45, hours: 8)),
        location: 'المسرح الكبير',
        capacity: 600,
        status: 'active',
        createdAt: now,
      ),
    ];
    for (final event in seeded) {
      await events.save(event);
      await database.insert(DatabaseConstants.rooms, {
        'id': 'room-${event.id}',
        'event_id': event.id,
        'name': 'القاعة الرئيسية',
        'capacity': event.capacity,
      });
      await database.insert(
        DatabaseConstants.sessions,
        SessionModel(
          id: 'session-${event.id}',
          eventId: event.id,
          roomId: 'room-${event.id}',
          title: 'الجلسة الافتتاحية',
          description: 'جلسة تمهيدية للفعالية.',
          startsAt: event.startsAt,
          endsAt: event.startsAt.add(const Duration(hours: 1)),
          maxAttendees: event.capacity,
        ).toMap(),
      );
    }
  }
}
