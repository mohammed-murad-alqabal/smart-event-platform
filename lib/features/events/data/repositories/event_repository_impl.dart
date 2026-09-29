import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../domain/entities/event.dart';
import '../../domain/repositories/event_repository.dart';
import '../models/event_model.dart';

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
  Future<void> save(Event event) => database
      .insert(DatabaseConstants.events, EventModel.fromEntity(event).toMap())
      .then((_) {});
  @override
  Future<void> update(Event event) => database
      .update(
        DatabaseConstants.events,
        EventModel.fromEntity(event).toMap(),
        where: 'id = ?',
        whereArgs: [event.id],
      )
      .then((_) {});
  @override
  Future<void> delete(String id) => database
      .delete(DatabaseConstants.events, where: 'id = ?', whereArgs: [id])
      .then((_) {});
}
