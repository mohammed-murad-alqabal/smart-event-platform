import '../entities/user.dart';
import '../entities/local_password_credential.dart';

abstract interface class AuthRepository {
  Future<User?> findByEmail(String email);
  Future<LocalPasswordCredential?> findCredentialByUserId(String userId);
  Future<void> saveUser(User user);
  Future<void> registerWithPassword({
    required User user,
    required String salt,
    required String passwordHash,
  });
}
