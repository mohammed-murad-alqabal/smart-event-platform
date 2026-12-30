import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../domain/entities/event.dart';
import '../../domain/repositories/event_repository.dart';
import '../models/event_model.dart';

final class EventRepositoryFailure implements Exception {
  const EventRepositoryFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

final class EventRepositoryImpl implements EventRepository {
  const EventRepositoryImpl(this.database);
  final LocalDatabase database;

  @override
  Future<List<Event>> list({String? organizerId}) async {
    final rows = await database.query(
      DatabaseConstants.events,
      where: organizerId == null ? null : 'organizer_id = ?',
      whereArgs: organizerId == null ? null : [organizerId],
      orderBy: 'starts_at ASC',
    );
    return rows.map(EventModel.fromMap).toList();
  }

  @override
  Future<Event?> findById(String id) async {
    final row = await database.findById(DatabaseConstants.events, id);
    return row == null ? null : EventModel.fromMap(row);
  }

  @override
  Future<void> save(Event event) async {
    await _validate(event);
    await database.insert(
      DatabaseConstants.events,
      EventModel.fromEntity(event).toMap(),
    );
  }

  @override
  Future<void> update(Event event) async {
    await _validate(event);
    final existing = await database.findById(
      DatabaseConstants.events,
      event.id,
    );
    if (existing == null) {
      throw const EventRepositoryFailure('الفعالية غير موجودة محلياً.');
    }

    final activeRegistrations = await database.rawQuery(
      '''SELECT COUNT(*) AS count FROM ${DatabaseConstants.registrations} r
         INNER JOIN ${DatabaseConstants.tickets} t ON t.registration_id = r.id
         WHERE r.event_id = ? AND t.status != 'cancelled' ''',
      [event.id],
    );
    final activeRegistrationCount = (activeRegistrations.single['count'] as num)
        .toInt();
    if (activeRegistrationCount > event.capacity) {
      throw const EventRepositoryFailure(
        'لا يمكن خفض السعة أقل من عدد التسجيلات النشطة.',
      );
    }

    final sessions = await database.query(
      DatabaseConstants.sessions,
      where: 'event_id = ?',
      whereArgs: [event.id],
    );
    for (final session in sessions) {
      final sessionStart = DateTime.tryParse(
        session['starts_at'] as String? ?? '',
      );
      final sessionEnd = DateTime.tryParse(session['ends_at'] as String? ?? '');
      if (sessionStart != null &&
          sessionEnd != null &&
          (sessionStart.isBefore(event.startsAt) ||
              sessionEnd.isAfter(event.endsAt))) {
        throw const EventRepositoryFailure(
          'تعديل فترة الفعالية يجعل جلسة قائمة خارج نطاقها.',
        );
      }
    }

    final changed = await database.update(
      DatabaseConstants.events,
      EventModel.fromEntity(event).toMap(),
      where: 'id = ?',
      whereArgs: [event.id],
    );
    if (changed == 0) {
      throw const EventRepositoryFailure('الفعالية غير موجودة محلياً.');
    }
  }

  @override
  Future<void> delete(String id) async {
    final dependentTables = <String>[
      DatabaseConstants.sessions,
      DatabaseConstants.registrations,
      DatabaseConstants.rooms,
      DatabaseConstants.speakers,
    ];
    for (final table in dependentTables) {
      final rows = await database.query(
        table,
        where: 'event_id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        throw const EventRepositoryFailure(
          'لا يمكن حذف فعالية مرتبطة بجلسات أو موارد أو تسجيلات.',
        );
      }
    }
    final changed = await database.delete(
      DatabaseConstants.events,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed == 0) {
      throw const EventRepositoryFailure('الفعالية غير موجودة محلياً.');
    }
  }

  Future<void> _validate(Event event) async {
    if (event.title.trim().isEmpty) {
      throw const EventRepositoryFailure('عنوان الفعالية مطلوب.');
    }
    if (!event.endsAt.isAfter(event.startsAt)) {
      throw const EventRepositoryFailure(
        'وقت نهاية الفعالية يجب أن يلي وقت بدايتها.',
      );
    }
    if (event.capacity <= 0) {
      throw const EventRepositoryFailure(
        'سعة الفعالية يجب أن تكون أكبر من صفر.',
      );
    }
    if (event.registrationClosesAt != null &&
        event.registrationClosesAt!.isAfter(event.startsAt)) {
      throw const EventRepositoryFailure(
        'موعد إغلاق التسجيل لا يمكن أن يكون بعد بدء الفعالية.',
      );
    }
    if (event.isPublished && event.status != 'active') {
      throw const EventRepositoryFailure('لا يمكن نشر فعالية غير نشطة.');
    }
  }
}
