import '../../domain/entities/user.dart';

final class UserModel extends User {
  const UserModel({
    required super.id,
    required super.name,
    required super.email,
    required super.role,
    required super.createdAt,
    super.phone = '',
  });

  factory UserModel.fromMap(Map<String, Object?> map) => UserModel(
    id: map['id']! as String,
    name: map['name']! as String,
    email: map['email']! as String,
    role: map['role']! as String,
    createdAt: DateTime.parse(map['created_at']! as String),
    phone: map['phone'] as String? ?? '',
  );

  factory UserModel.fromEntity(User value) => UserModel(
    id: value.id,
    name: value.name,
    email: value.email,
    role: value.role,
    createdAt: value.createdAt,
    phone: value.phone,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'email': email,
    'phone': phone,
    'role': role,
    'created_at': createdAt.toIso8601String(),
  };
}
