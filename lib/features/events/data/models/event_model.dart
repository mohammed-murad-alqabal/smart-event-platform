import '../../domain/entities/event.dart';

final class EventModel extends Event {
  const EventModel({
    required super.id,
    required super.organizerId,
    required super.title,
    required super.description,
    required super.startsAt,
    required super.endsAt,
    super.registrationClosesAt,
    required super.location,
    super.latitude,
    super.longitude,
    required super.capacity,
    super.eventType,
    super.roomCount,
    super.qrEnabled,
    super.publicRegistrationEnabled,
    super.registeredCount,
    super.isPublished,
    required super.status,
    required super.createdAt,
  });

  factory EventModel.fromMap(Map<String, Object?> map) => EventModel(
    id: map['id']! as String,
    organizerId: map['organizer_id']! as String,
    title: map['title']! as String,
    description: map['description']! as String,
    startsAt: DateTime.parse(map['starts_at']! as String),
    endsAt: DateTime.parse(map['ends_at']! as String),
    registrationClosesAt: (map['registration_closes_at'] as String?) == null
        ? null
        : DateTime.parse(map['registration_closes_at']! as String),
    location: map['location']! as String,
    latitude: map['latitude'] as double?,
    longitude: map['longitude'] as double?,
    capacity: (map['capacity']! as num).toInt(),
    eventType: map['event_type'] as String? ?? Event.defaultEventType,
    roomCount: (map['room_count'] as num?)?.toInt() ?? Event.defaultRoomCount,
    qrEnabled: _readBool(map['qr_enabled'], Event.defaultQrEnabled),
    publicRegistrationEnabled: _readBool(
      map['public_registration_enabled'],
      Event.defaultPublicRegistrationEnabled,
    ),
    registeredCount: (map['registered_count'] as num?)?.toInt() ?? 0,
    isPublished: _readBool(map['is_published'], false),
    status: map['status']! as String,
    createdAt: DateTime.parse(map['created_at']! as String),
  );

  factory EventModel.fromEntity(Event value) => EventModel(
    id: value.id,
    organizerId: value.organizerId,
    title: value.title,
    description: value.description,
    startsAt: value.startsAt,
    endsAt: value.endsAt,
    registrationClosesAt: value.registrationClosesAt,
    location: value.location,
    latitude: value.latitude,
    longitude: value.longitude,
    capacity: value.capacity,
    eventType: value.eventType,
    roomCount: value.roomCount,
    qrEnabled: value.qrEnabled,
    publicRegistrationEnabled: value.publicRegistrationEnabled,
    registeredCount: value.registeredCount,
    isPublished: value.isPublished,
    status: value.status,
    createdAt: value.createdAt,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'organizer_id': organizerId,
    'title': title,
    'description': description,
    'starts_at': startsAt.toUtc().toIso8601String(),
    'ends_at': endsAt.toUtc().toIso8601String(),
    'registration_closes_at': registrationClosesAt?.toUtc().toIso8601String(),
    'location': location,
    'latitude': latitude,
    'longitude': longitude,
    'capacity': capacity,
    'event_type': eventType,
    'room_count': roomCount,
    'qr_enabled': qrEnabled ? 1 : 0,
    'public_registration_enabled': publicRegistrationEnabled ? 1 : 0,
    'registered_count': registeredCount,
    'is_published': isPublished ? 1 : 0,
    'status': status,
    'created_at': createdAt.toUtc().toIso8601String(),
  };

  static bool _readBool(Object? value, bool fallback) => switch (value) {
    bool value => value,
    num value => value != 0,
    _ => fallback,
  };
}
