class Event {
  static const defaultEventType = 'conference';
  static const defaultRoomCount = 1;
  static const defaultQrEnabled = true;
  static const defaultPublicRegistrationEnabled = true;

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
  final String status;
  final DateTime createdAt;
}
