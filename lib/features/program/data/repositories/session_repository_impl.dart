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
    await database.delete(
      DatabaseConstants.sessions,
      where: 'id = ?',
      whereArgs: [id],
    );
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
