final class TicketModel {
  const TicketModel({
    required this.id,
    required this.registrationId,
    required this.qrNonce,
    required this.issuedAt,
    required this.status,
  });
  final String id;
  final String registrationId;
  final String qrNonce;
  final DateTime issuedAt;
  final String status;

  factory TicketModel.fromMap(Map<String, Object?> map) => TicketModel(
    id: map['id']! as String,
    registrationId: map['registration_id']! as String,
    qrNonce: map['qr_nonce']! as String,
    issuedAt: DateTime.parse(map['issued_at']! as String),
    status: map['status']! as String,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'registration_id': registrationId,
    'qr_nonce': qrNonce,
    'issued_at': issuedAt.toIso8601String(),
    'status': status,
  };
}
