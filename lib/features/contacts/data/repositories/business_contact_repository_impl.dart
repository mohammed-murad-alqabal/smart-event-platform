import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../../../core/sync/sync_operation.dart';
import '../../../../core/sync/sync_queue_repository.dart';
import '../models/business_contact_model.dart';

final class DuplicateBusinessContactException implements Exception {
  const DuplicateBusinessContactException();

  @override
  String toString() => 'جهة الاتصال موجودة مسبقاً على هذا الجهاز.';
}

final class BusinessContactRepositoryImpl {
  BusinessContactRepositoryImpl(this.database, {required this.localOwnerId})
    : _syncQueue = SyncQueueRepository(database);

  final LocalDatabase database;
  final String localOwnerId;
  final SyncQueueRepository _syncQueue;

  Future<List<BusinessContactModel>> listForOwner(String ownerId) async {
    if (ownerId != localOwnerId) return const [];
    final rows = await database.query(
      DatabaseConstants.businessContacts,
      where: 'owner_id = ?',
      whereArgs: [localOwnerId],
      orderBy: 'updated_at DESC',
    );
    return rows.map(BusinessContactModel.fromMap).toList();
  }

  Future<void> save(BusinessContactModel contact) async {
    if (contact.source == 'qr') {
      throw ArgumentError('جهات QR تُحفظ محلياً عبر مسار الاستيراد المخصص.');
    }
    _requireLocalOwner(contact.ownerId);
    await database.transaction((tx) async {
      await tx.insert(DatabaseConstants.businessContacts, contact.toMap());
      await _syncQueue.enqueueInTransaction(
        tx,
        ownerUid: contact.ownerId,
        entityType: 'contact',
        entityId: contact.id,
        operation: SyncOperationType.create,
        payload: contact.toMap(),
      );
    });
  }

  /// Imports a QR contact to this device only after the receiver confirms.
  /// The repository is bound to a single account scope and enqueues no sync.
  Future<void> saveImportedLocally(BusinessContactModel contact) async {
    if (contact.source != 'qr') {
      throw ArgumentError('يجب أن يكون مصدر جهة الاتصال رمز QR.');
    }
    _requireLocalOwner(contact.ownerId);
    await database.transaction((tx) async {
      final existing = await tx.query(
        DatabaseConstants.businessContacts,
        where: 'owner_id = ?',
        whereArgs: [localOwnerId],
      );
      final email = contact.email.trim().toLowerCase();
      final phone = _normalizePhone(contact.phone);
      final duplicate = existing.any((row) {
        final existingId = row['id'] as String? ?? '';
        final existingEmail = (row['email'] as String? ?? '')
            .trim()
            .toLowerCase();
        final existingPhone = _normalizePhone(row['phone'] as String? ?? '');
        return existingId == contact.id ||
            (email.isNotEmpty && email == existingEmail) ||
            (phone.isNotEmpty && phone == existingPhone);
      });
      if (duplicate) throw const DuplicateBusinessContactException();
      await tx.insert(DatabaseConstants.businessContacts, contact.toMap());
    });
  }

  Future<void> update(BusinessContactModel contact) async {
    if (contact.ownerId != localOwnerId) return;
    await database.transaction((tx) async {
      final existing = await tx.query(
        DatabaseConstants.businessContacts,
        columns: ['source'],
        where: 'id = ? AND owner_id = ?',
        whereArgs: [contact.id, localOwnerId],
        limit: 1,
      );
      if (existing.isEmpty) return;
      final source = existing.first['source'] as String? ?? contact.source;
      final values = contact.toMap();
      // Keep the original source so editing cannot opt a QR import into sync.
      values['source'] = source;
      final changed = await tx.update(
        DatabaseConstants.businessContacts,
        values,
        where: 'id = ? AND owner_id = ?',
        whereArgs: [contact.id, localOwnerId],
      );
      if (changed == 0 || source == 'qr') return;
      await _syncQueue.enqueueInTransaction(
        tx,
        ownerUid: localOwnerId,
        entityType: 'contact',
        entityId: contact.id,
        operation: SyncOperationType.update,
        payload: values,
      );
    });
  }

  Future<void> delete(String id, String ownerId) async {
    if (ownerId != localOwnerId) return;
    await database.transaction((tx) async {
      final rows = await tx.query(
        DatabaseConstants.businessContacts,
        where: 'id = ? AND owner_id = ?',
        whereArgs: [id, localOwnerId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final isLocalOnlyQr = rows.first['source'] == 'qr';
      await tx.delete(
        DatabaseConstants.businessContacts,
        where: 'id = ? AND owner_id = ?',
        whereArgs: [id, localOwnerId],
      );
      if (isLocalOnlyQr) return;
      await _syncQueue.enqueueInTransaction(
        tx,
        ownerUid: localOwnerId,
        entityType: 'contact',
        entityId: id,
        operation: SyncOperationType.delete,
        payload: rows.first,
      );
    });
  }

  void _requireLocalOwner(String ownerId) {
    if (ownerId.isEmpty || ownerId != localOwnerId) {
      throw StateError('لا يمكن تعديل جهات اتصال خارج نطاق الحساب الحالي.');
    }
  }

  static String _normalizePhone(String input) {
    final asciiDigits = String.fromCharCodes(
      input.runes.map((rune) {
        if (rune >= 0x0660 && rune <= 0x0669) return rune - 0x0660 + 0x30;
        if (rune >= 0x06F0 && rune <= 0x06F9) return rune - 0x06F0 + 0x30;
        return rune;
      }),
    );
    final normalized = asciiDigits.replaceAll(RegExp(r'[\s().-]'), '');
    return normalized.startsWith('00')
        ? '+${normalized.substring(2)}'
        : normalized;
  }
}
