import 'dart:convert';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'database_constants.dart';
import 'database_schema.dart';
import 'local_database.dart';
import 'sync_schema.dart';

/// تنفيذ SQLite المحلي. لا ينفذ أي قراءة أو كتابة عبر الشبكة.
final class SqfliteLocalDatabase implements LocalDatabase {
  SqfliteLocalDatabase({String? databasePath, String? databaseName})
    : _databasePath = databasePath,
      _databaseName = _resolveDatabaseName(databasePath, databaseName),
      _singleInstance = true;

  SqfliteLocalDatabase.testing({
    required String databasePath,
    bool singleInstance = true,
  }) : _databasePath = databasePath,
       _databaseName = null,
       _singleInstance = singleInstance;

  final String? _databasePath;
  final String? _databaseName;
  final bool _singleInstance;
  Database? _database;

  /// يحول نطاق التخزين إلى اسم ملف ثابت لا يمكنه إنشاء مسار فرعي.
  ///
  /// تستخدم قاعدة الضيف نطاقاً منفصلاً عن UID يحمل النص "guest". لا يعتمد
  /// هذا الترميز على مسار النظام أو على اسم UID الخام، كما أن حذف padding
  /// يجعل الاسم صالحاً للاستخدام كاسم ملف على المنصات المدعومة.
  static String databaseNameForScope(String? scopeUid) {
    final scope = scopeUid == null || scopeUid.isEmpty
        ? 'guest'
        : 'uid:$scopeUid';
    final encoded = base64Url.encode(utf8.encode(scope)).replaceAll('=', '');
    return 'smart_event_platform_scope_$encoded.sqlite';
  }

  static String? _resolveDatabaseName(
    String? databasePath,
    String? databaseName,
  ) {
    if (databasePath != null && databaseName != null) {
      throw ArgumentError('مرر databasePath أو databaseName فقط، وليس كليهما.');
    }
    if (databaseName == null) return null;
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.-]*\.sqlite$')
        .hasMatch(databaseName)) {
      throw ArgumentError.value(
        databaseName,
        'databaseName',
        'يجب أن يكون اسم ملف SQLite آمناً دون فواصل مسار.',
      );
    }
    return databaseName;
  }

  /// اسم الملف الفعلي عند استخدام `databaseName` أو الاسم القديم الافتراضي.
  String get databaseName => _databaseName ?? DatabaseConstants.databaseName;

  Database get _db {
    final database = _database;
    if (database == null) {
      throw StateError('قاعدة البيانات غير مفتوحة. استدعِ open() أولاً.');
    }
    return database;
  }

  @override
  Future<void> open() async {
    if (_database != null) return;

    final filePath =
        _databasePath ?? path.join(await getDatabasesPath(), databaseName);

    _database = await openDatabase(
      filePath,
      version: DatabaseConstants.databaseVersion,
      singleInstance: _singleInstance,
      onConfigure: (db) async {
        // Separate foreground/background SQLite connections must wait for a
        // short writer transaction instead of failing BEGIN IMMEDIATE as locked.
        // PRAGMA busy_timeout returns a row containing the configured timeout,
        // which Android's native SQLiteDatabase requires executing via rawQuery.
        await db.rawQuery('PRAGMA busy_timeout = 5000');
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) => DatabaseSchema.create(db),
      onUpgrade: (db, oldVersion, newVersion) async {
        await DatabaseMigrations.run(db, oldVersion, newVersion);
      },
    );
  }

  @override
  Future<void> close() async {
    final database = _database;
    _database = null;
    await database?.close();
  }

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    ConflictAlgorithm conflictAlgorithm = ConflictAlgorithm.abort,
  }) => _db.insert(table, values, conflictAlgorithm: conflictAlgorithm);

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    required String where,
    required List<Object?> whereArgs,
  }) => _db.update(table, values, where: where, whereArgs: whereArgs);

  @override
  Future<int> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  }) => _db.delete(table, where: where, whereArgs: whereArgs);

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
    int? offset,
  }) => _db.query(
    table,
    columns: columns,
    where: where,
    whereArgs: whereArgs,
    orderBy: orderBy,
    limit: limit,
    offset: offset,
  );

  @override
  Future<Map<String, Object?>?> findById(String table, String id) async {
    final rows = await query(table, where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  @override
  Future<T> transaction<T>(Future<T> Function(Transaction tx) action) =>
      _db.transaction(action);
}

abstract final class DatabaseMigrations {
  static Future<void> run(
    DatabaseExecutor db,
    int oldVersion,
    int newVersion,
  ) async {
    // أضف migration غير مدمرة لكل إصدار جديد. لا تحذف جداول أو بيانات هنا.
    for (var version = oldVersion + 1; version <= newVersion; version++) {
      switch (version) {
        case 2:
          await SyncSchema.create(db);
          break;
        case 3:
          await db.execute(
            "ALTER TABLE ${DatabaseConstants.users} ADD COLUMN phone TEXT NOT NULL DEFAULT ''",
          );
          await db.execute('''
            CREATE TABLE ${DatabaseConstants.localCredentials} (
              user_id TEXT PRIMARY KEY,
              salt TEXT NOT NULL,
              password_hash TEXT NOT NULL,
              created_at TEXT NOT NULL,
              FOREIGN KEY (user_id) REFERENCES ${DatabaseConstants.users}(id) ON DELETE CASCADE
            )
          ''');
          break;
        case 4:
          await db.execute(
            "ALTER TABLE ${DatabaseConstants.events} ADD COLUMN event_type TEXT NOT NULL DEFAULT 'conference'",
          );
          await db.execute(
            'ALTER TABLE ${DatabaseConstants.events} ADD COLUMN room_count INTEGER NOT NULL DEFAULT 1 CHECK (room_count > 0)',
          );
          await db.execute(
            'ALTER TABLE ${DatabaseConstants.events} ADD COLUMN qr_enabled INTEGER NOT NULL DEFAULT 1 CHECK (qr_enabled IN (0, 1))',
          );
          await db.execute(
            'ALTER TABLE ${DatabaseConstants.events} ADD COLUMN public_registration_enabled INTEGER NOT NULL DEFAULT 1 CHECK (public_registration_enabled IN (0, 1))',
          );
          break;
        case 5:
          await db.execute(
            'ALTER TABLE ${DatabaseConstants.events} ADD COLUMN registered_count INTEGER NOT NULL DEFAULT 0 CHECK (registered_count >= 0)',
          );
          await db.execute(
            'ALTER TABLE ${DatabaseConstants.events} ADD COLUMN is_published INTEGER NOT NULL DEFAULT 0 CHECK (is_published IN (0, 1))',
          );
          break;
        case 6:
          await db.execute(
            "ALTER TABLE ${DatabaseConstants.events} ADD COLUMN organizing_entity TEXT NOT NULL DEFAULT ''",
          );
          await db.execute(
            "ALTER TABLE ${DatabaseConstants.events} ADD COLUMN purpose TEXT NOT NULL DEFAULT ''",
          );
          await db.execute(
            "ALTER TABLE ${DatabaseConstants.events} ADD COLUMN objectives_json TEXT NOT NULL DEFAULT '[]'",
          );
          await db.execute(
            "ALTER TABLE ${DatabaseConstants.events} ADD COLUMN target_audience TEXT NOT NULL DEFAULT ''",
          );
          await db.execute(
            "ALTER TABLE ${DatabaseConstants.events} ADD COLUMN tracks_json TEXT NOT NULL DEFAULT '[]'",
          );
          await db.execute(
            "ALTER TABLE ${DatabaseConstants.events} ADD COLUMN country TEXT NOT NULL DEFAULT ''",
          );
          await db.execute(
            "ALTER TABLE ${DatabaseConstants.events} ADD COLUMN city TEXT NOT NULL DEFAULT ''",
          );
          break;
        case 7:
          await DatabaseSchema.createSessionAttachments(db);
          break;
        case 8:
          await DatabaseSchema.createScaleIndexes(db);
          break;
      }
    }
  }
}
