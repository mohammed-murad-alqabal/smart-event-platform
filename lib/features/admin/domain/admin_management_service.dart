import '../../../core/database/database_constants.dart';
import '../../../core/database/local_database.dart';
import '../../auth/data/models/user_model.dart';
import '../../auth/domain/entities/user.dart';
import '../../events/data/models/event_model.dart';
import '../../events/domain/entities/event.dart';

class AdminManagementFailure implements Exception {
  const AdminManagementFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// حالات الاستخدام المحلية الخاصة بالمدير.
/// كل عملية تتحقق من الدور داخل طبقة المجال، لا في الواجهة فقط.
final class AdminManagementService {
  const AdminManagementService(this.database);
  final LocalDatabase database;

  /// يعيد true فقط قبل اكتمال تهيئة الجهاز، مع ترحيل أي مدير قديم إلى حالة
  /// مكتملة حتى لا يظهر معالج التهيئة لمجرد أن قاعدة البيانات أقدم.
  Future<bool> isFirstAdminSetupRequired() => database.transaction((tx) async {
    final settings = await tx.query(
      DatabaseConstants.appSettings,
      columns: const ['value'],
      where: 'key = ?',
      whereArgs: const [DatabaseConstants.firstAdminSetupCompletedKey],
      limit: 1,
    );
    if (settings.isNotEmpty && settings.single['value'] == 'true') return false;

    final existingAdmins = await tx.query(
      DatabaseConstants.users,
      columns: const ['id'],
      where: 'role = ?',
      whereArgs: const ['admin'],
      limit: 1,
    );
    if (existingAdmins.isEmpty) return true;

    final setting = {
      'key': DatabaseConstants.firstAdminSetupCompletedKey,
      'value': 'true',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (settings.isEmpty) {
      await tx.insert(DatabaseConstants.appSettings, setting);
    } else {
      await tx.update(
        DatabaseConstants.appSettings,
        {'value': 'true', 'updated_at': setting['updated_at']},
        where: 'key = ?',
        whereArgs: const [DatabaseConstants.firstAdminSetupCompletedKey],
      );
    }
    return false;
  });

  /// ينشئ أول مدير واعتماده وعلامة الإغلاق داخل معاملة SQLite واحدة.
  Future<User> createFirstAdmin({
    required User user,
    required String salt,
    required String passwordHash,
  }) async {
    final email = user.email.trim().toLowerCase();
    final name = user.name.trim();
    if (user.role != 'admin') {
      throw const AdminManagementFailure('يجب أن يكون الحساب الأول مديراً.');
    }
    if (user.id.trim().isEmpty || name.isEmpty || email.isEmpty) {
      throw const AdminManagementFailure('الاسم والبريد الإلكتروني مطلوبان.');
    }
    if (salt.isEmpty || passwordHash.isEmpty) {
      throw const AdminManagementFailure('تعذر إنشاء اعتماد محلي آمن.');
    }
    final normalizedUser = User(
      id: user.id,
      name: name,
      email: email,
      role: 'admin',
      phone: user.phone.trim(),
      createdAt: user.createdAt,
    );

    return database.transaction((tx) async {
      final settings = await tx.query(
        DatabaseConstants.appSettings,
        columns: const ['value'],
        where: 'key = ?',
        whereArgs: const [DatabaseConstants.firstAdminSetupCompletedKey],
        limit: 1,
      );
      final admins = await tx.query(
        DatabaseConstants.users,
        columns: const ['id'],
        where: 'role = ?',
        whereArgs: const ['admin'],
        limit: 1,
      );
      if ((settings.isNotEmpty && settings.single['value'] == 'true') ||
          admins.isNotEmpty) {
        throw const AdminManagementFailure(
          'تم إعداد المدير الأول مسبقاً على هذا الجهاز.',
        );
      }
      final duplicate = await tx.query(
        DatabaseConstants.users,
        columns: const ['id'],
        where: 'LOWER(email) = ?',
        whereArgs: [email],
        limit: 1,
      );
      if (duplicate.isNotEmpty) {
        throw const AdminManagementFailure(
          'البريد الإلكتروني مستخدم في حساب محلي آخر.',
        );
      }

      await tx.insert(
        DatabaseConstants.users,
        UserModel.fromEntity(normalizedUser).toMap(),
      );
      await tx.insert(DatabaseConstants.localCredentials, {
        'user_id': normalizedUser.id,
        'salt': salt,
        'password_hash': passwordHash,
        'created_at': normalizedUser.createdAt.toUtc().toIso8601String(),
      });
      final completedSetting = {
        'key': DatabaseConstants.firstAdminSetupCompletedKey,
        'value': 'true',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (settings.isEmpty) {
        await tx.insert(DatabaseConstants.appSettings, completedSetting);
      } else {
        await tx.update(
          DatabaseConstants.appSettings,
          {'value': 'true', 'updated_at': completedSetting['updated_at']},
          where: 'key = ?',
          whereArgs: const [DatabaseConstants.firstAdminSetupCompletedKey],
        );
      }
      return normalizedUser;
    });
  }

  Future<List<User>> listUsers({required User actor, String? search}) async {
    await _requireAdmin(actor);
    final query = search?.trim();
    final rows = await database.query(
      DatabaseConstants.users,
      where: query == null || query.isEmpty
          ? null
          : 'name LIKE ? OR email LIKE ?',
      whereArgs: query == null || query.isEmpty
          ? null
          : ['%$query%', '%$query%'],
      orderBy: 'created_at DESC',
    );
    return rows.map(UserModel.fromMap).toList();
  }

  Future<List<Event>> listEvents({required User actor}) async {
    await _requireAdmin(actor);
    final rows = await database.query(
      DatabaseConstants.events,
      orderBy: 'starts_at ASC',
    );
    return rows.map(EventModel.fromMap).toList();
  }

  Future<User> createUser({
    required User actor,
    required User user,
    required String salt,
    required String passwordHash,
  }) async {
    await _requireAdmin(actor);
    final email = user.email.trim().toLowerCase();
    final name = user.name.trim();
    if (name.isEmpty || email.isEmpty) {
      throw const AdminManagementFailure(
        'اسم المستخدم والبريد الإلكتروني مطلوبان.',
      );
    }
    if (!{'participant', 'organizer', 'admin'}.contains(user.role)) {
      throw const AdminManagementFailure('الدور المحدد غير صالح.');
    }
    if (salt.isEmpty || passwordHash.isEmpty) {
      throw const AdminManagementFailure('تعذر إنشاء اعتماد محلي آمن للحساب.');
    }
    final normalized = User(
      id: user.id,
      name: name,
      email: email,
      role: user.role,
      phone: user.phone.trim(),
      createdAt: user.createdAt,
    );
    return database.transaction((tx) async {
      final duplicate = await tx.query(
        DatabaseConstants.users,
        columns: const ['id'],
        where: 'LOWER(email) = ?',
        whereArgs: [email],
        limit: 1,
      );
      if (duplicate.isNotEmpty) {
        throw const AdminManagementFailure(
          'البريد الإلكتروني مستخدم في حساب محلي آخر.',
        );
      }
      await tx.insert(
        DatabaseConstants.users,
        UserModel.fromEntity(normalized).toMap(),
      );
      await tx.insert(DatabaseConstants.localCredentials, {
        'user_id': normalized.id,
        'salt': salt,
        'password_hash': passwordHash,
        'created_at': normalized.createdAt.toUtc().toIso8601String(),
      });
      return normalized;
    });
  }

  Future<User> updateUser({required User actor, required User user}) async {
    await _requireAdmin(actor);
    if (user.id == actor.id && user.role != 'admin') {
      throw const AdminManagementFailure(
        'لا يمكنك إزالة صلاحية المدير من حسابك الحالي.',
      );
    }
    final normalizedEmail = user.email.trim().toLowerCase();
    final normalizedName = user.name.trim();
    if (normalizedName.isEmpty || normalizedEmail.isEmpty) {
      throw const AdminManagementFailure(
        'اسم المستخدم والبريد الإلكتروني مطلوبان.',
      );
    }
    if (!{'participant', 'organizer', 'admin'}.contains(user.role)) {
      throw const AdminManagementFailure('الدور المحدد غير صالح.');
    }
    final normalizedUser = User(
      id: user.id,
      name: normalizedName,
      email: normalizedEmail,
      role: user.role,
      phone: user.phone.trim(),
      createdAt: user.createdAt,
    );
    return database.transaction((tx) async {
      final existing = await tx.query(
        DatabaseConstants.users,
        columns: const ['role'],
        where: 'id = ?',
        whereArgs: [user.id],
        limit: 1,
      );
      if (existing.isEmpty) {
        throw const AdminManagementFailure('المستخدم غير موجود محلياً.');
      }
      if (existing.single['role'] == 'admin' && user.role != 'admin') {
        final count = await tx.rawQuery(
          'SELECT COUNT(*) AS count FROM ${DatabaseConstants.users} WHERE role = ?',
          const ['admin'],
        );
        if ((count.single['count'] as num).toInt() <= 1) {
          throw const AdminManagementFailure(
            'يجب الإبقاء على مدير واحد على الأقل في هذا الجهاز.',
          );
        }
      }
      final duplicate = await tx.query(
        DatabaseConstants.users,
        columns: const ['id'],
        where: 'LOWER(email) = ? AND id != ?',
        whereArgs: [normalizedEmail, user.id],
        limit: 1,
      );
      if (duplicate.isNotEmpty) {
        throw const AdminManagementFailure('البريد الإلكتروني مستخدم مسبقاً.');
      }
      await tx.update(
        DatabaseConstants.users,
        UserModel.fromEntity(normalizedUser).toMap(),
        where: 'id = ?',
        whereArgs: [user.id],
      );
      return normalizedUser;
    });
  }

  Future<void> deleteUser({required User actor, required String userId}) async {
    await _requireAdmin(actor);
    if (userId == actor.id) {
      throw const AdminManagementFailure('لا يمكنك حذف حساب المدير الحالي.');
    }
    await database.transaction((tx) async {
      final user = await tx.query(
        DatabaseConstants.users,
        columns: const ['role'],
        where: 'id = ?',
        whereArgs: [userId],
        limit: 1,
      );
      if (user.isEmpty) {
        throw const AdminManagementFailure('المستخدم غير موجود محلياً.');
      }
      if (user.single['role'] == 'admin') {
        final count = await tx.rawQuery(
          'SELECT COUNT(*) AS count FROM ${DatabaseConstants.users} WHERE role = ?',
          const ['admin'],
        );
        if ((count.single['count'] as num).toInt() <= 1) {
          throw const AdminManagementFailure(
            'لا يمكن حذف آخر مدير على هذا الجهاز.',
          );
        }
      }
      final ownedEvents = await tx.query(
        DatabaseConstants.events,
        columns: const ['id'],
        where: 'organizer_id = ?',
        whereArgs: [userId],
        limit: 1,
      );
      if (ownedEvents.isNotEmpty) {
        throw const AdminManagementFailure(
          'لا يمكن حذف حساب يملك فعاليات. انقل الفعاليات أو عالجها أولاً.',
        );
      }
      await tx.delete(
        DatabaseConstants.users,
        where: 'id = ?',
        whereArgs: [userId],
      );
    });
  }

  Future<Event> updateEventStatus({
    required User actor,
    required String eventId,
    required String status,
  }) async {
    await _requireAdmin(actor);
    const allowed = {'draft', 'active', 'completed', 'archived'};
    if (!allowed.contains(status)) {
      throw const AdminManagementFailure('حالة الفعالية غير صالحة.');
    }
    final event = await database.findById(DatabaseConstants.events, eventId);
    if (event == null) {
      throw const AdminManagementFailure('الفعالية غير موجودة محلياً.');
    }
    final updated = EventModel.fromMap({...event, 'status': status});
    await database.update(
      DatabaseConstants.events,
      {'status': status},
      where: 'id = ?',
      whereArgs: [eventId],
    );
    return updated;
  }

  Future<void> deleteEvent({
    required User actor,
    required String eventId,
  }) async {
    await _requireAdmin(actor);
    await database.transaction((tx) async {
      final event = await tx.query(
        DatabaseConstants.events,
        columns: const ['id'],
        where: 'id = ?',
        whereArgs: [eventId],
        limit: 1,
      );
      if (event.isEmpty) {
        throw const AdminManagementFailure('الفعالية غير موجودة محلياً.');
      }
      for (final table in const [
        DatabaseConstants.sessions,
        DatabaseConstants.registrations,
        DatabaseConstants.rooms,
        DatabaseConstants.speakers,
      ]) {
        final rows = await tx.query(
          table,
          columns: const ['id'],
          where: 'event_id = ?',
          whereArgs: [eventId],
          limit: 1,
        );
        if (rows.isNotEmpty) {
          throw const AdminManagementFailure(
            'لا يمكن حذف فعالية مرتبطة ببيانات أو جلسات أو تسجيلات.',
          );
        }
      }
      final deleted = await tx.delete(
        DatabaseConstants.events,
        where: 'id = ?',
        whereArgs: [eventId],
      );
      if (deleted == 0) {
        throw const AdminManagementFailure('الفعالية غير موجودة محلياً.');
      }
    });
  }

  Future<void> _requireAdmin(User actor) async {
    if (actor.id.trim().isEmpty || actor.role != 'admin') {
      throw const AdminManagementFailure('هذه العملية متاحة للمدير فقط.');
    }
    final persisted = await database.findById(
      DatabaseConstants.users,
      actor.id,
    );
    if (persisted == null || persisted['role'] != 'admin') {
      throw const AdminManagementFailure(
        'حساب المدير غير موجود أو لم تعد صلاحية المدير صالحة.',
      );
    }
  }
}
