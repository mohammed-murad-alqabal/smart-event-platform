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
    this.organizingEntity = '',
    this.purpose = '',
    this.objectives = const [],
    this.targetAudience = '',
    this.tracks = const [],
    this.country = '',
    this.city = '',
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

  /// العنوان التفصيلي للمكان، مع بقاء الاسم السابق متوافقاً مع السجلات القديمة.
  final String location;
  final double? latitude;
  final double? longitude;
  final String organizingEntity;
  final String purpose;
  final List<String> objectives;
  final String targetAudience;
  final List<String> tracks;
  final String country;
  final String city;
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

  String get displayLocation => [location, city, country]
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toSet()
      .join('، ');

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
    bool clearCoordinates = false,
    String? organizingEntity,
    String? purpose,
    List<String>? objectives,
    String? targetAudience,
    List<String>? tracks,
    String? country,
    String? city,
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
    latitude: clearCoordinates ? null : latitude ?? this.latitude,
    longitude: clearCoordinates ? null : longitude ?? this.longitude,
    organizingEntity: organizingEntity ?? this.organizingEntity,
    purpose: purpose ?? this.purpose,
    objectives: objectives ?? this.objectives,
    targetAudience: targetAudience ?? this.targetAudience,
    tracks: tracks ?? this.tracks,
    country: country ?? this.country,
    city: city ?? this.city,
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
