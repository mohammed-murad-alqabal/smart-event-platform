import 'dart:convert';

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
    super.organizingEntity,
    super.purpose,
    super.objectives,
    super.targetAudience,
    super.tracks,
    super.country,
    super.city,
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
    latitude: (map['latitude'] as num?)?.toDouble(),
    longitude: (map['longitude'] as num?)?.toDouble(),
    organizingEntity: map['organizing_entity'] as String? ?? '',
    purpose: map['purpose'] as String? ?? '',
    objectives: _readStringList(map['objectives_json'] ?? map['objectives']),
    targetAudience: map['target_audience'] as String? ?? '',
    tracks: _readStringList(map['tracks_json'] ?? map['tracks']),
    country: map['country'] as String? ?? '',
    city: map['city'] as String? ?? '',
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
    organizingEntity: value.organizingEntity,
    purpose: value.purpose,
    objectives: List<String>.unmodifiable(value.objectives),
    targetAudience: value.targetAudience,
    tracks: List<String>.unmodifiable(value.tracks),
    country: value.country,
    city: value.city,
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
    'organizing_entity': organizingEntity,
    'purpose': purpose,
    'objectives_json': jsonEncode(_normalizedList(objectives)),
    'target_audience': targetAudience,
    'tracks_json': jsonEncode(_normalizedList(tracks)),
    'country': country,
    'city': city,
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

  static List<String> _readStringList(Object? raw) {
    Object? decoded = raw;
    if (raw is String) {
      try {
        decoded = jsonDecode(raw);
      } on FormatException {
        return const [];
      }
    }
    if (decoded is! List) return const [];
    return _normalizedList(decoded.whereType<String>());
  }

  static List<String> _normalizedList(Iterable<String> values) => values
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toSet()
      .toList(growable: false);

  static bool _readBool(Object? value, bool fallback) => switch (value) {
    bool value => value,
    num value => value != 0,
    _ => fallback,
  };
}
