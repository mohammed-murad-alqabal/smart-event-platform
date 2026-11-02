final class LocalPasswordCredential {
  const LocalPasswordCredential({
    required this.userId,
    required this.salt,
    required this.passwordHash,
    required this.createdAt,
  });

  final String userId;
  final String salt;
  final String passwordHash;
  final DateTime createdAt;
}
