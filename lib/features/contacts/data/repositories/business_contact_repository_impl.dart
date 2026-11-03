import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../../../../core/sync/sync_operation.dart';
import '../../../../core/sync/sync_queue_repository.dart';
import '../models/business_contact_model.dart';

final class BusinessContactRepositoryImpl {
  BusinessContactRepositoryImpl(this.database)
    : _syncQueue = SyncQueueRepository(database);

  final LocalDatabase database;
  final SyncQueueRepository _syncQueue;

  Future<List<BusinessContactModel>> listForOwner(String ownerId) async {
    final rows = await database.query(
      DatabaseConstants.businessContacts,
      where: 'owner_id = ?',
      whereArgs: [ownerId],
      orderBy: 'updated_at DESC',
    );
    return rows.map(BusinessContactModel.fromMap).toList();
  }

  Future<void> save(BusinessContactModel contact) async {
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

  Future<void> update(BusinessContactModel contact) async {
    await database.transaction((tx) async {
      final changed = await tx.update(
        DatabaseConstants.businessContacts,
        contact.toMap(),
        where: 'id = ? AND owner_id = ?',
        whereArgs: [contact.id, contact.ownerId],
      );
      if (changed == 0) return;
      await _syncQueue.enqueueInTransaction(
        tx,
        ownerUid: contact.ownerId,
        entityType: 'contact',
        entityId: contact.id,
        operation: SyncOperationType.update,
        payload: contact.toMap(),
      );
    });
  }

  Future<void> delete(String id, String ownerId) async {
    await database.transaction((tx) async {
      final rows = await tx.query(
        DatabaseConstants.businessContacts,
        where: 'id = ? AND owner_id = ?',
        whereArgs: [id, ownerId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      await tx.delete(
        DatabaseConstants.businessContacts,
        where: 'id = ? AND owner_id = ?',
        whereArgs: [id, ownerId],
      );
      await _syncQueue.enqueueInTransaction(
        tx,
        ownerUid: ownerId,
        entityType: 'contact',
        entityId: id,
        operation: SyncOperationType.delete,
        payload: rows.first,
      );
    });
  }
}
