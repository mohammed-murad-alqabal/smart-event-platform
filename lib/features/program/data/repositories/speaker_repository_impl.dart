import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../domain/entities/speaker.dart';
import '../../domain/repositories/speaker_repository.dart';
import '../models/speaker_model.dart';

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
  Future<void> save(Speaker speaker) async => database.insert(
    DatabaseConstants.speakers,
    SpeakerModel.fromEntity(speaker).toMap(),
  );
  @override
  Future<void> update(Speaker speaker) async => database.update(
    DatabaseConstants.speakers,
    SpeakerModel.fromEntity(speaker).toMap(),
    where: 'id = ?',
    whereArgs: [speaker.id],
  );
  @override
  Future<void> delete(String id) async => database.delete(
    DatabaseConstants.speakers,
    where: 'id = ?',
    whereArgs: [id],
  );
}
