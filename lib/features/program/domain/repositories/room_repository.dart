import '../entities/room.dart';

abstract interface class RoomRepository {
  Future<List<Room>> listByEvent(String eventId);
  Future<Room?> findById(String id);
  Future<void> save(Room room);
  Future<void> update(Room room);
  Future<void> delete(String id);
}
