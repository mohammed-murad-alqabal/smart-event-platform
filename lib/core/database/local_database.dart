/// عقد قاعدة البيانات المحلية؛ التنفيذ الفعلي سيستخدم sqflite وmigrations.
abstract interface class LocalDatabase {
  Future<void> open();
  Future<void> close();
  Future<List<Map<String, Object?>>> query(String table);
}
