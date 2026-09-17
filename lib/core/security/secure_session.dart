/// عقد سيُنفذ عبر flutter_secure_storage.
abstract interface class SecureSession {
  Future<void> saveUserId(String userId);
  Future<String?> readUserId();
  Future<void> clear();
}
