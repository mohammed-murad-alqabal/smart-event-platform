import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../domain/entities/room.dart';
import '../../domain/repositories/room_repository.dart';
import '../models/room_model.dart';

final class RoomRepositoryFailure implements Exception {
  const RoomRepositoryFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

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
  Future<void> save(Room room) async {
    await _validate(room);
    await database.insert(
      DatabaseConstants.rooms,
      RoomModel.fromEntity(room).toMap(),
    );
  }

  @override
  Future<void> update(Room room) async {
    await _validate(room);
    final existing = await database.findById(DatabaseConstants.rooms, room.id);
    if (existing == null) {
      throw const RoomRepositoryFailure('القاعة غير موجودة محلياً.');
    }

    final sessions = await database.query(
      DatabaseConstants.sessions,
      where: 'room_id = ?',
      whereArgs: [room.id],
    );
    for (final session in sessions) {
      final maxAttendees = (session['max_attendees'] as num?)?.toInt();
      if (maxAttendees != null && maxAttendees > room.capacity) {
        throw const RoomRepositoryFailure(
          'لا يمكن خفض سعة القاعة أقل من جلسة مرتبطة بها.',
        );
      }
    }

    final changed = await database.update(
      DatabaseConstants.rooms,
      RoomModel.fromEntity(room).toMap(),
      where: 'id = ?',
      whereArgs: [room.id],
    );
    if (changed == 0) {
      throw const RoomRepositoryFailure('القاعة غير موجودة محلياً.');
    }
  }

  @override
  Future<void> delete(String id) async {
    final sessions = await database.query(
      DatabaseConstants.sessions,
      where: 'room_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (sessions.isNotEmpty) {
      throw const RoomRepositoryFailure('لا يمكن حذف قاعة مرتبطة بجلسة قائمة.');
    }
    final changed = await database.delete(
      DatabaseConstants.rooms,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed == 0) {
      throw const RoomRepositoryFailure('القاعة غير موجودة محلياً.');
    }
  }

  Future<void> _validate(Room room) async {
    if (room.name.trim().isEmpty) {
      throw const RoomRepositoryFailure('اسم القاعة مطلوب.');
    }
    if (room.capacity <= 0) {
      throw const RoomRepositoryFailure('سعة القاعة يجب أن تكون أكبر من صفر.');
    }
    final event = await database.findById(
      DatabaseConstants.events,
      room.eventId,
    );
    if (event == null) {
      throw const RoomRepositoryFailure(
        'الفعالية المرتبطة بالقاعة غير موجودة.',
      );
    }
  }
}
