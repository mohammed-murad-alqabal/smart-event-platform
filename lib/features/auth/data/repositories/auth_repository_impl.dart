import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../models/user_model.dart';

final class AuthRepositoryImpl implements AuthRepository {
  const AuthRepositoryImpl(this.database);
  final LocalDatabase database;
  @override
  Future<User?> findByEmail(String email) async {
    final rows = await database.query(
      DatabaseConstants.users,
      where: 'email = ?',
      whereArgs: [email],
      limit: 1,
    );
    return rows.isEmpty ? null : UserModel.fromMap(rows.first);
  }

  @override
  Future<void> saveUser(User user) => database
      .insert(DatabaseConstants.users, UserModel.fromEntity(user).toMap())
      .then((_) {});
}
