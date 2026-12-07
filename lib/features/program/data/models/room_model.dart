import '../../domain/entities/room.dart';

final class RoomModel extends Room {
  const RoomModel({
    required super.id,
    required super.eventId,
    required super.name,
    required super.capacity,
  });

  factory RoomModel.fromMap(Map<String, Object?> map) => RoomModel(
    id: map['id']! as String,
    eventId: map['event_id']! as String,
    name: map['name']! as String,
    capacity: map['capacity']! as int,
  );

  factory RoomModel.fromEntity(Room value) => RoomModel(
    id: value.id,
    eventId: value.eventId,
    name: value.name,
    capacity: value.capacity,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'event_id': eventId,
    'name': name,
    'capacity': capacity,
  };
}
