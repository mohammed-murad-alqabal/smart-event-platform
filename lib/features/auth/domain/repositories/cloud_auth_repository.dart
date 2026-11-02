import '../entities/user.dart';

abstract interface class CloudAuthRepository {
  Stream<User?> watchAuthState();

  Future<User> signIn({required String email, required String password});

  Future<User> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String requestedRole,
  });

  Future<void> sendPasswordResetEmail(String email);

  Future<void> signOut();
}
