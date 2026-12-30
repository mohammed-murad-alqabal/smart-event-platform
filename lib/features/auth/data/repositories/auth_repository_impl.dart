import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../domain/entities/user.dart';
import '../../domain/entities/local_password_credential.dart';
import '../../domain/repositories/auth_repository.dart';
import '../models/user_model.dart';

final class AuthRepositoryImpl implements AuthRepository {
  const AuthRepositoryImpl(this.database);
  final LocalDatabase database;
  @override
  Future<User?> findByEmail(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    final rows = await database.query(
      DatabaseConstants.users,
      where: 'LOWER(email) = ?',
      whereArgs: [normalizedEmail],
      limit: 1,
    );
    return rows.isEmpty ? null : UserModel.fromMap(rows.first);
  }

  @override
  Future<LocalPasswordCredential?> findCredentialByUserId(String userId) async {
    final rows = await database.query(
      DatabaseConstants.localCredentials,
      where: 'user_id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return LocalPasswordCredential(
      userId: row['user_id']! as String,
      salt: row['salt']! as String,
      passwordHash: row['password_hash']! as String,
      createdAt: DateTime.parse(row['created_at']! as String),
    );
  }

  @override
  Future<void> saveUser(User user) => database.transaction((transaction) async {
    final existing = await transaction.query(
      DatabaseConstants.users,
      where: 'id = ?',
      whereArgs: [user.id],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      await transaction.update(
        DatabaseConstants.users,
        UserModel.fromEntity(user).toMap(),
        where: 'id = ?',
        whereArgs: [user.id],
      );
      return;
    }
    await transaction.insert(
      DatabaseConstants.users,
      UserModel.fromEntity(user).toMap(),
    );
  });

  Future<void> migrateLocalIdentityToCloud({
    required String localUserId,
    required User cloudUser,
  }) => database.transaction((transaction) async {
    if (localUserId == cloudUser.id) {
      await transaction.update(
        DatabaseConstants.users,
        UserModel.fromEntity(cloudUser).toMap(),
        where: 'id = ?',
        whereArgs: [localUserId],
      );
      return;
    }

    final localRows = await transaction.query(
      DatabaseConstants.users,
      where: 'id = ?',
      whereArgs: [localUserId],
      limit: 1,
    );
    if (localRows.isEmpty ||
        (localRows.first['email']! as String).trim().toLowerCase() !=
            cloudUser.email.trim().toLowerCase()) {
      throw StateError('تغيّر الحساب المحلي أثناء تسجيل الدخول؛ أعد المحاولة.');
    }

    final cloudRows = await transaction.query(
      DatabaseConstants.users,
      where: 'id = ?',
      whereArgs: [cloudUser.id],
      limit: 1,
    );
    if (cloudRows.isNotEmpty) {
      throw StateError('معرّف الحساب السحابي موجود محلياً مسبقاً.');
    }

    await transaction.update(
      DatabaseConstants.users,
      {
        'email':
            '${localUserId}_migrating_${DateTime.now().microsecondsSinceEpoch}@invalid.local',
      },
      where: 'id = ?',
      whereArgs: [localUserId],
    );
    await transaction.insert(
      DatabaseConstants.users,
      UserModel.fromEntity(cloudUser).toMap(),
    );

    for (final (table, column) in [
      (DatabaseConstants.events, 'organizer_id'),
      (DatabaseConstants.registrations, 'user_id'),
      (DatabaseConstants.savedSessions, 'user_id'),
      (DatabaseConstants.sessionRatings, 'user_id'),
      (DatabaseConstants.businessContacts, 'owner_id'),
      (DatabaseConstants.localCredentials, 'user_id'),
    ]) {
      await transaction.update(
        table,
        {column: cloudUser.id},
        where: '$column = ?',
        whereArgs: [localUserId],
      );
    }
    await transaction.delete(
      DatabaseConstants.users,
      where: 'id = ?',
      whereArgs: [localUserId],
    );
  });

  @override
  Future<void> registerWithPassword({
    required User user,
    required String salt,
    required String passwordHash,
  }) => database.transaction((transaction) async {
    await transaction.insert(
      DatabaseConstants.users,
      UserModel.fromEntity(user).toMap(),
    );
    await transaction.insert(DatabaseConstants.localCredentials, {
      'user_id': user.id,
      'salt': salt,
      'password_hash': passwordHash,
      'created_at': user.createdAt.toUtc().toIso8601String(),
    });
  });
}
