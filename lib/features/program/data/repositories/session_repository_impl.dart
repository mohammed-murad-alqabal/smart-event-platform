import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../domain/entities/session.dart';
import '../../domain/repositories/program_repository.dart';
import '../models/session_model.dart';

class SessionRepositoryFailure implements Exception {
  const SessionRepositoryFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

final class SessionRepositoryImpl implements ProgramRepository {
  const SessionRepositoryImpl(this.database);
  final LocalDatabase database;

  @override
  Future<List<Session>> listByEvent(String eventId) async {
    final rows = await database.query(
      DatabaseConstants.sessions,
      where: 'event_id = ?',
      whereArgs: [eventId],
      orderBy: 'starts_at ASC',
    );
    return rows.map(SessionModel.fromMap).toList();
  }

  @override
  Future<Session?> findById(String id) async {
    final row = await database.findById(DatabaseConstants.sessions, id);
    return row == null ? null : SessionModel.fromMap(row);
  }

  @override
  Future<void> save(Session session) async {
    await _validate(session);
    await database.insert(
      DatabaseConstants.sessions,
      SessionModel.fromEntity(session).toMap(),
    );
  }

  @override
  Future<void> update(Session session) async {
    await _validate(session);
    final changed = await database.update(
      DatabaseConstants.sessions,
      SessionModel.fromEntity(session).toMap(),
      where: 'id = ?',
      whereArgs: [session.id],
    );
    if (changed == 0) {
      throw const SessionRepositoryFailure('الجلسة غير موجودة محلياً.');
    }
  }

  @override
  Future<void> delete(String id) async {
    await database.transaction((tx) async {
      final session = await tx.query(
        DatabaseConstants.sessions,
        columns: const ['id'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (session.isEmpty) {
        throw const SessionRepositoryFailure('الجلسة غير موجودة محلياً.');
      }
      for (final table in const [
        DatabaseConstants.attendance,
        DatabaseConstants.sessionRatings,
      ]) {
        final records = await tx.query(
          table,
          columns: const ['id'],
          where: 'session_id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (records.isNotEmpty) {
          throw const SessionRepositoryFailure(
            'لا يمكن حذف جلسة لها سجلات حضور أو تقييمات محفوظة.',
          );
        }
      }
      final changed = await tx.delete(
        DatabaseConstants.sessions,
        where: 'id = ?',
        whereArgs: [id],
      );
      if (changed == 0) {
        throw const SessionRepositoryFailure('الجلسة غير موجودة محلياً.');
      }
    });
  }

  Future<void> _validate(Session session) async {
    if (session.title.trim().isEmpty) {
      throw const SessionRepositoryFailure('عنوان الجلسة مطلوب.');
    }
    if (!session.endsAt.isAfter(session.startsAt)) {
      throw const SessionRepositoryFailure(
        'وقت نهاية الجلسة يجب أن يلي وقت بدايتها.',
      );
    }
    if (session.maxAttendees != null && session.maxAttendees! <= 0) {
      throw const SessionRepositoryFailure(
        'الحد الأقصى للحضور يجب أن يكون أكبر من صفر.',
      );
    }
    final event = await database.findById(
      DatabaseConstants.events,
      session.eventId,
    );
    if (event == null) {
      throw const SessionRepositoryFailure(
        'الفعالية المرتبطة بالجلسة غير موجودة.',
      );
    }
    final eventStart = DateTime.tryParse(event['starts_at'] as String? ?? '');
    final eventEnd = DateTime.tryParse(event['ends_at'] as String? ?? '');
    if (eventStart == null || eventEnd == null) {
      throw const SessionRepositoryFailure(
        'تواريخ الفعالية المرتبطة غير صحيحة.',
      );
    }
    if (session.startsAt.isBefore(eventStart) ||
        session.endsAt.isAfter(eventEnd)) {
      throw const SessionRepositoryFailure(
        'يجب أن تقع الجلسة داخل فترة الفعالية.',
      );
    }
    if (session.roomId != null) {
      final room = await database.findById(
        DatabaseConstants.rooms,
        session.roomId!,
      );
      if (room == null || room['event_id'] != session.eventId) {
        throw const SessionRepositoryFailure(
          'القاعة لا تنتمي إلى الفعالية المحددة.',
        );
      }
      final roomCapacity = (room['capacity'] as num?)?.toInt();
      if (roomCapacity != null &&
          session.maxAttendees != null &&
          session.maxAttendees! > roomCapacity) {
        throw const SessionRepositoryFailure(
          'سعة الجلسة تتجاوز سعة القاعة المحددة.',
        );
      }
      final overlappingRows = await database.query(
        DatabaseConstants.sessions,
        where: 'room_id = ? AND id != ?',
        whereArgs: [session.roomId, session.id],
      );
      for (final row in overlappingRows) {
        final existingStart = DateTime.tryParse(
          row['starts_at'] as String? ?? '',
        );
        final existingEnd = DateTime.tryParse(row['ends_at'] as String? ?? '');
        if (existingStart != null &&
            existingEnd != null &&
            session.startsAt.isBefore(existingEnd) &&
            session.endsAt.isAfter(existingStart)) {
          throw const SessionRepositoryFailure(
            'القاعة محجوزة لجلسة أخرى في هذا التوقيت.',
          );
        }
      }
    }
    if (session.speakerId != null) {
      final speaker = await database.findById(
        DatabaseConstants.speakers,
        session.speakerId!,
      );
      if (speaker == null || speaker['event_id'] != session.eventId) {
        throw const SessionRepositoryFailure(
          'المتحدث لا ينتمي إلى الفعالية المحددة.',
        );
      }
    }
  }
}
