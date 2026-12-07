import 'dart:convert';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../core/database/database_constants.dart';
import '../core/database/local_database.dart';
import '../core/database/sqflite_local_database.dart';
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
    DateTime Function()? clock,
  }) : this._(database, scopeUid: scopeUid, clock: clock);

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

  /// يفتح مخزن الجهاز المشترك لكل الحسابات المحلية.
  ///
  /// يبقى `scopeUid` هنا معرف مالك محلي لجهات الاتصال فقط؛ لا يحدد اسم ملف
  /// SQLite. لا تُزرع بيانات العرض إلا إذا طُلب ذلك صراحةً.
  static Future<LocalAppData> open({
    String? scopeUid,
    bool seedDemo = false,
  }) async {
    final data = LocalAppData._(
      SqfliteLocalDatabase(databaseName: DatabaseConstants.databaseName),
      scopeUid: scopeUid ?? '',
    );
    await data.database.open();
    if (seedDemo) await data._seedIfEmpty();
    return data;
  }

  /// Opens an isolated database file for tests without invoking legacy import.
  static Future<LocalAppData> openForTesting({
    required String databaseName,
    String? scopeUid,
    bool seedDemo = false,
  }) async {
    final data = LocalAppData._(
      SqfliteLocalDatabase(databaseName: databaseName),
      scopeUid: scopeUid ?? '',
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
      final isPublished = ((event['is_published'] as num?)?.toInt() ?? 0) != 0;
      if (!isPublished) {
        throw StateError('الفعالية غير متاحة للمشاركين على هذا الجهاز.');
      }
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
    });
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
    await database.transaction((tx) async {
      final deleted = await tx.delete(
        DatabaseConstants.savedSessions,
        where: 'user_id = ? AND session_id = ?',
        whereArgs: [userId, sessionId],
      );
      if (deleted == 0) return;
    });
  }

  Future<List<Session>> recommendationsForUser(String userId) async {
    final localEvents = await events.list();
    final eventsById = {for (final event in localEvents) event.id: event};
    final publishedEventIds = localEvents
        .where((event) => event.isPublished)
        .map((event) => event.id)
        .toSet();
    final sessions =
        (await database.query(
          DatabaseConstants.sessions,
          orderBy: 'starts_at ASC',
        )).map(SessionModel.fromMap).where((session) {
          return publishedEventIds.contains(session.eventId);
        }).toList();
    final sessionsById = {for (final session in sessions) session.id: session};
    final now = _clock().toUtc();
    final savedRows = await savedSessions.listForUser(userId);
    // Ratings are read only from this already-open device-local SQLite file.
    // A rating is eligible only when a same-event registration's ticket has a
    // matching attendance row and the rating was recorded after attendance and
    // session end.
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
    });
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
        isPublished: true,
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
        isPublished: true,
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
        isPublished: true,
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
