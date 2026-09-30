import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// عقد حفظ هوية المستخدم الحالي محلياً دون شبكة.
abstract interface class SecureSession {
  Future<void> saveUserId(String userId);
  Future<String?> readUserId();
  Future<void> clear();
}

final class FlutterSecureSession implements SecureSession {
  const FlutterSecureSession({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _userIdKey = 'smart_event.current_user_id';
  final FlutterSecureStorage _storage;

  @override
  Future<void> saveUserId(String userId) =>
      _storage.write(key: _userIdKey, value: userId);

  @override
  Future<String?> readUserId() => _storage.read(key: _userIdKey);

  @override
  Future<void> clear() => _storage.delete(key: _userIdKey);
}
