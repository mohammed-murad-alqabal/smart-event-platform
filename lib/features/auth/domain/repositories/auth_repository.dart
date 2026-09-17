import '../entities/user.dart';
abstract interface class AuthRepository {
  Future<User?> findByEmail(String email);
  Future<void> saveUser(User user);
}
