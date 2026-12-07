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

  Future<List<User>> listUsers({required User actor, String? search}) async {
    _requireAdmin(actor);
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
    _requireAdmin(actor);
    final rows = await database.query(
      DatabaseConstants.events,
      orderBy: 'starts_at ASC',
    );
    return rows.map(EventModel.fromMap).toList();
  }

  Future<User> updateUser({required User actor, required User user}) async {
    _requireAdmin(actor);
    if (user.id == actor.id && user.role != 'admin') {
      throw const AdminManagementFailure(
        'لا يمكنك إزالة صلاحية المدير من حسابك الحالي.',
      );
    }
    if (user.name.trim().isEmpty || user.email.trim().isEmpty) {
      throw const AdminManagementFailure(
        'اسم المستخدم والبريد الإلكتروني مطلوبان.',
      );
    }
    if (!{'participant', 'organizer', 'admin'}.contains(user.role)) {
      throw const AdminManagementFailure('الدور المحدد غير صالح.');
    }
    final duplicate = await database.query(
      DatabaseConstants.users,
      columns: ['id'],
      where: 'email = ? AND id != ?',
      whereArgs: [user.email.trim(), user.id],
      limit: 1,
    );
    if (duplicate.isNotEmpty) {
      throw const AdminManagementFailure('البريد الإلكتروني مستخدم مسبقاً.');
    }
    final changed = await database.update(
      DatabaseConstants.users,
      UserModel.fromEntity(user).toMap(),
      where: 'id = ?',
      whereArgs: [user.id],
    );
    if (changed == 0) {
      throw const AdminManagementFailure('المستخدم غير موجود محلياً.');
    }
    return user;
  }

  Future<void> deleteUser({required User actor, required String userId}) async {
    _requireAdmin(actor);
    if (userId == actor.id) {
      throw const AdminManagementFailure('لا يمكنك حذف حساب المدير الحالي.');
    }
    final ownedEvents = await database.query(
      DatabaseConstants.events,
      columns: ['id'],
      where: 'organizer_id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (ownedEvents.isNotEmpty) {
      throw const AdminManagementFailure(
        'لا يمكن حذف منظم يملك فعاليات. غيّر دوره أو عالج فعالياته أولاً.',
      );
    }
    final deleted = await database.delete(
      DatabaseConstants.users,
      where: 'id = ?',
      whereArgs: [userId],
    );
    if (deleted == 0) {
      throw const AdminManagementFailure('المستخدم غير موجود محلياً.');
    }
  }

  Future<Event> updateEventStatus({
    required User actor,
    required String eventId,
    required String status,
  }) async {
    _requireAdmin(actor);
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
    _requireAdmin(actor);
    final deleted = await database.delete(
      DatabaseConstants.events,
      where: 'id = ?',
      whereArgs: [eventId],
    );
    if (deleted == 0) {
      throw const AdminManagementFailure('الفعالية غير موجودة محلياً.');
    }
  }

  void _requireAdmin(User actor) {
    if (actor.role != 'admin') {
      throw const AdminManagementFailure('هذه العملية متاحة للمدير فقط.');
    }
  }
}
