final class BusinessContactModel {
  const BusinessContactModel({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.company,
    required this.email,
    required this.phone,
    required this.source,
    required this.consentedAt,
    required this.createdAt,
    required this.updatedAt,
  });
  final String id;
  final String ownerId;
  final String name;
  final String company;
  final String email;
  final String phone;
  final String source;
  final DateTime consentedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory BusinessContactModel.fromMap(Map<String, Object?> map) =>
      BusinessContactModel(
        id: map['id']! as String,
        ownerId: map['owner_id']! as String,
        name: map['name']! as String,
        company: map['company']! as String,
        email: map['email']! as String,
        phone: map['phone']! as String,
        source: map['source']! as String,
        consentedAt: DateTime.parse(map['consented_at']! as String),
        createdAt: DateTime.parse(map['created_at']! as String),
        updatedAt: DateTime.parse(map['updated_at']! as String),
      );
  Map<String, Object?> toMap() => {
    'id': id,
    'owner_id': ownerId,
    'name': name,
    'company': company,
    'email': email,
    'phone': phone,
    'source': source,
    'consented_at': consentedAt.toIso8601String(),
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };
}
