class User {
  const User({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.createdAt,
    this.phone = '',
  });

  final String id;
  final String name;
  final String email;
  final String role;
  final DateTime createdAt;
  final String phone;
}
