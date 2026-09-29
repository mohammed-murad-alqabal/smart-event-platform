import '../../../../core/database/database_constants.dart';
import '../../../../core/database/local_database.dart';
import '../models/business_contact_model.dart';

final class BusinessContactRepositoryImpl {
  const BusinessContactRepositoryImpl(this.database);
  final LocalDatabase database;

  Future<List<BusinessContactModel>> listForOwner(String ownerId) async {
    final rows = await database.query(
      DatabaseConstants.businessContacts,
      where: 'owner_id = ?',
      whereArgs: [ownerId],
      orderBy: 'updated_at DESC',
    );
    return rows.map(BusinessContactModel.fromMap).toList();
  }

  Future<void> save(BusinessContactModel contact) async =>
      database.insert(DatabaseConstants.businessContacts, contact.toMap());
  Future<void> update(BusinessContactModel contact) async => database.update(
    DatabaseConstants.businessContacts,
    contact.toMap(),
    where: 'id = ? AND owner_id = ?',
    whereArgs: [contact.id, contact.ownerId],
  );
  Future<void> delete(String id, String ownerId) async => database.delete(
    DatabaseConstants.businessContacts,
    where: 'id = ? AND owner_id = ?',
    whereArgs: [id, ownerId],
  );
}
