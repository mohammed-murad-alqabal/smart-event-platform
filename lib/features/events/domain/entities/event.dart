final class Event {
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
  final String status;
  final DateTime createdAt;
}
