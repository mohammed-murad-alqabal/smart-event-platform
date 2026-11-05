class Event {
  static const defaultEventType = 'conference';
  static const defaultRoomCount = 1;
  static const defaultQrEnabled = true;
  static const defaultPublicRegistrationEnabled = true;
  static const publicCatalogOrganizerId = '__public_event_catalog__';

  const Event({
    required this.id,
    required this.organizerId,
    required this.title,
    required this.description,
    required this.startsAt,
    required this.endsAt,
    this.registrationClosesAt,
    required this.location,
    this.latitude,
    this.longitude,
    required this.capacity,
    this.eventType = defaultEventType,
    this.roomCount = defaultRoomCount,
    this.qrEnabled = defaultQrEnabled,
    this.publicRegistrationEnabled = defaultPublicRegistrationEnabled,
    this.registeredCount = 0,
    this.isPublished = false,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String organizerId;
  final String title;
  final String description;
  final DateTime startsAt;
  final DateTime endsAt;
  final DateTime? registrationClosesAt;
  final String location;
  final double? latitude;
  final double? longitude;
  final int capacity;
  final String eventType;
  final int roomCount;
  final bool qrEnabled;
  final bool publicRegistrationEnabled;
  final int registeredCount;
  final bool isPublished;
  final String status;
  final DateTime createdAt;

  bool get isPublicCatalogEvent => organizerId == publicCatalogOrganizerId;

  Event copyWith({
    String? organizerId,
    String? title,
    String? description,
    DateTime? startsAt,
    DateTime? endsAt,
    DateTime? registrationClosesAt,
    String? location,
    double? latitude,
    double? longitude,
    int? capacity,
    String? eventType,
    int? roomCount,
    bool? qrEnabled,
    bool? publicRegistrationEnabled,
    int? registeredCount,
    bool? isPublished,
    String? status,
  }) => Event(
    id: id,
    organizerId: organizerId ?? this.organizerId,
    title: title ?? this.title,
    description: description ?? this.description,
    startsAt: startsAt ?? this.startsAt,
    endsAt: endsAt ?? this.endsAt,
    registrationClosesAt: registrationClosesAt ?? this.registrationClosesAt,
    location: location ?? this.location,
    latitude: latitude ?? this.latitude,
    longitude: longitude ?? this.longitude,
    capacity: capacity ?? this.capacity,
    eventType: eventType ?? this.eventType,
    roomCount: roomCount ?? this.roomCount,
    qrEnabled: qrEnabled ?? this.qrEnabled,
    publicRegistrationEnabled:
        publicRegistrationEnabled ?? this.publicRegistrationEnabled,
    registeredCount: registeredCount ?? this.registeredCount,
    isPublished: isPublished ?? this.isPublished,
    status: status ?? this.status,
    createdAt: createdAt,
  );
}
