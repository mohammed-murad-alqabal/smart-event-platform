import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../domain/entities/room.dart';
import '../../domain/repositories/room_repository.dart';
import '../models/room_model.dart';

final class RoomRepositoryImpl implements RoomRepository {
  const RoomRepositoryImpl(this.database);
  final LocalDatabase database;

  @override
  Future<List<Room>> listByEvent(String eventId) async {
    final rows = await database.query(
      DatabaseConstants.rooms,
      where: 'event_id = ?',
      whereArgs: [eventId],
      orderBy: 'name ASC',
    );
    return rows.map(RoomModel.fromMap).toList();
  }

  @override
  Future<Room?> findById(String id) async {
    final row = await database.findById(DatabaseConstants.rooms, id);
    return row == null ? null : RoomModel.fromMap(row);
  }

  @override
  Future<void> save(Room room) async => database.insert(
    DatabaseConstants.rooms,
    RoomModel.fromEntity(room).toMap(),
  );
  @override
  Future<void> update(Room room) async => database.update(
    DatabaseConstants.rooms,
    RoomModel.fromEntity(room).toMap(),
    where: 'id = ?',
    whereArgs: [room.id],
  );
  @override
  Future<void> delete(String id) async => database.delete(
    DatabaseConstants.rooms,
    where: 'id = ?',
    whereArgs: [id],
  );
}
