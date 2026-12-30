import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../domain/entities/speaker.dart';
import '../../domain/repositories/speaker_repository.dart';
import '../models/speaker_model.dart';

final class SpeakerRepositoryFailure implements Exception {
  const SpeakerRepositoryFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

final class SpeakerRepositoryImpl implements SpeakerRepository {
  const SpeakerRepositoryImpl(this.database);
  final LocalDatabase database;

  @override
  Future<List<Speaker>> listByEvent(String eventId) async {
    final rows = await database.query(
      DatabaseConstants.speakers,
      where: 'event_id = ?',
      whereArgs: [eventId],
      orderBy: 'name ASC',
    );
    return rows.map(SpeakerModel.fromMap).toList();
  }

  @override
  Future<Speaker?> findById(String id) async {
    final row = await database.findById(DatabaseConstants.speakers, id);
    return row == null ? null : SpeakerModel.fromMap(row);
  }

  @override
  Future<void> save(Speaker speaker) async {
    await _validate(speaker);
    await database.insert(
      DatabaseConstants.speakers,
      SpeakerModel.fromEntity(speaker).toMap(),
    );
  }

  @override
  Future<void> update(Speaker speaker) async {
    await _validate(speaker);
    final changed = await database.update(
      DatabaseConstants.speakers,
      SpeakerModel.fromEntity(speaker).toMap(),
      where: 'id = ?',
      whereArgs: [speaker.id],
    );
    if (changed == 0) {
      throw const SpeakerRepositoryFailure('المتحدث غير موجود محلياً.');
    }
  }

  @override
  Future<void> delete(String id) async {
    final sessions = await database.query(
      DatabaseConstants.sessions,
      where: 'speaker_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (sessions.isNotEmpty) {
      throw const SpeakerRepositoryFailure(
        'لا يمكن حذف متحدث مرتبط بجلسة قائمة.',
      );
    }
    final changed = await database.delete(
      DatabaseConstants.speakers,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed == 0) {
      throw const SpeakerRepositoryFailure('المتحدث غير موجود محلياً.');
    }
  }

  Future<void> _validate(Speaker speaker) async {
    if (speaker.name.trim().isEmpty) {
      throw const SpeakerRepositoryFailure('اسم المتحدث مطلوب.');
    }
    final event = await database.findById(
      DatabaseConstants.events,
      speaker.eventId,
    );
    if (event == null) {
      throw const SpeakerRepositoryFailure(
        'الفعالية المرتبطة بالمتحدث غير موجودة.',
      );
    }
  }
}
