import 'package:sqflite/sqflite.dart';

/// عقد التخزين المحلي.
/// لا يعتمد هذا العقد على اتصال الشبكة أو على خدمة سحابية.
abstract interface class LocalDatabase {
  Future<void> open();
  Future<void> close();

  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    ConflictAlgorithm conflictAlgorithm = ConflictAlgorithm.abort,
  });

  Future<int> update(
    String table,
    Map<String, Object?> values, {
    required String where,
    required List<Object?> whereArgs,
  });

  Future<int> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  });

  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
    int? offset,
  });

  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]);

  Future<Map<String, Object?>?> findById(String table, String id);

  Future<T> transaction<T>(Future<T> Function(Transaction tx) action);
}
