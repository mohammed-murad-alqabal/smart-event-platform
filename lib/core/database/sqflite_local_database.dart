import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'database_constants.dart';
import 'database_schema.dart';
import 'local_database.dart';
import 'sync_schema.dart';

/// تنفيذ SQLite المحلي. لا ينفذ أي قراءة أو كتابة عبر الشبكة.
final class SqfliteLocalDatabase implements LocalDatabase {
  SqfliteLocalDatabase({
    String? databasePath,
    String? databaseName,
    Directory? legacyImportDirectory,
  }) : _databasePath = databasePath,
       _legacyImportDirectory = legacyImportDirectory,
       _databaseName = _resolveDatabaseName(databasePath, databaseName),
       _singleInstance = true;

  SqfliteLocalDatabase.testing({
    required String databasePath,
    bool singleInstance = true,
  }) : _databasePath = databasePath,
       _legacyImportDirectory = null,
       _databaseName = null,
       _singleInstance = singleInstance;

  final String? _databasePath;
  final Directory? _legacyImportDirectory;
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

  Future<String> createBackup(Directory backupDirectory) async {
    if (_database == null) {
      throw StateError('قاعدة البيانات غير مفتوحة. استدعِ open() أولاً.');
    }
    await backupDirectory.create(recursive: true);
    final timestamp = DateTime.now()
        .toUtc()
        .toIso8601String()
        .replaceAll(':', '')
        .replaceAll('-', '')
        .replaceAll('.', '-');
    final backupPath = path.join(
      backupDirectory.path,
      'smart_event_platform_$timestamp.sqlite',
    );
    final destination = File(backupPath);
    if (await destination.exists()) {
      throw StateError('مسار النسخة الاحتياطية موجود بالفعل.');
    }

    await _db.rawQuery('PRAGMA wal_checkpoint(FULL)');
    final escapedPath = backupPath.replaceAll("'", "''");
    await _db.execute("VACUUM INTO '$escapedPath'");
    await _validateBackup(destination);
    return destination.path;
  }

  Future<void> restoreBackup(File backupFile) async {
    if (!await backupFile.exists()) {
      throw ArgumentError.value(
        backupFile.path,
        'backupFile',
        'ملف النسخة الاحتياطية غير موجود.',
      );
    }
    await _validateBackup(backupFile);

    final targetPath =
        _databasePath ?? path.join(await getDatabasesPath(), databaseName);
    final target = File(targetPath);
    await target.parent.create(recursive: true);
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final staged = File('$targetPath.restore-$timestamp');
    final previous = File('$targetPath.pre-restore-$timestamp');
    await staged.writeAsBytes(await backupFile.readAsBytes(), flush: true);
    await _validateBackup(staged);

    final database = _database;
    _database = null;
    await database?.close();

    var targetMoved = false;
    try {
      if (await target.exists()) {
        await target.rename(previous.path);
        targetMoved = true;
      }
      await staged.rename(targetPath);
      await open();
      if (await previous.exists()) {
        await previous.delete();
      }
    } catch (error) {
      await staged.delete().catchError((_) => staged);
      if (targetMoved && await previous.exists()) {
        await target.delete().catchError((_) => target);
        await previous.rename(targetPath);
      }
      await open();
      rethrow;
    } finally {
      if (await staged.exists()) await staged.delete();
    }
  }

  Future<void> _validateBackup(File backupFile) async {
    if (await backupFile.length() == 0) {
      throw StateError('ملف النسخة الاحتياطية فارغ.');
    }
    Database? backup;
    try {
      backup = await openDatabase(
        backupFile.path,
        readOnly: true,
        singleInstance: false,
      );
      final result = await backup.rawQuery('PRAGMA integrity_check');
      if (result.isEmpty ||
          result.first.values.firstWhere(
                (value) => value is String,
                orElse: () => '',
              ) !=
              'ok') {
        throw StateError('فشل فحص سلامة النسخة الاحتياطية.');
      }
      final requiredTables = const {
        DatabaseConstants.users,
        DatabaseConstants.events,
        DatabaseConstants.registrations,
        DatabaseConstants.tickets,
        DatabaseConstants.attendance,
        DatabaseConstants.sessions,
      };
      final tableRows = await backup.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final tableNames = tableRows
          .map((row) => row['name'] as String?)
          .whereType<String>()
          .toSet();
      if (!tableNames.containsAll(requiredTables)) {
        throw StateError(
          'ملف النسخة لا يحتوي مخطط قاعدة بيانات المنصة المطلوب.',
        );
      }
      final versions = await backup.rawQuery('PRAGMA user_version');
      final backupVersion = versions.isEmpty
          ? 0
          : (versions.first['user_version'] as num?)?.toInt() ?? 0;
      if (backupVersion < 1 ||
          backupVersion > DatabaseConstants.databaseVersion) {
        throw StateError(
          'إصدار مخطط النسخة الاحتياطية غير مدعوم على هذا الجهاز.',
        );
      }
    } finally {
      await backup?.close();
    }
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
      onCreate: (db, version) async {
        await DatabaseSchema.create(db);
        await SyncSchema.create(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        await DatabaseMigrations.run(db, oldVersion, newVersion);
      },
    );
    final importDirectory = _legacyImportDirectory;
    if (importDirectory != null ||
        (_databasePath == null &&
            databaseName == DatabaseConstants.databaseName)) {
      await _importLegacyScopedDatabases(
        filePath,
        sourceDirectory: importDirectory,
      );
    }
  }

  static const _legacyImportOrder = <String>[
    DatabaseConstants.users,
    DatabaseConstants.localCredentials,
    DatabaseConstants.events,
    DatabaseConstants.rooms,
    DatabaseConstants.speakers,
    DatabaseConstants.sessions,
    DatabaseConstants.sessionAttachments,
    DatabaseConstants.registrations,
    DatabaseConstants.tickets,
    DatabaseConstants.attendance,
    DatabaseConstants.savedSessions,
    DatabaseConstants.sessionRatings,
    DatabaseConstants.businessContacts,
  ];

  Future<void> _importLegacyScopedDatabases(
    String targetPath, {
    Directory? sourceDirectory,
  }) async {
    final directory = sourceDirectory ?? Directory(await getDatabasesPath());
    if (!await directory.exists()) return;
    final sources = await directory
        .list(followLinks: false)
        .where(
          (entry) =>
              entry is File &&
              entry.path != targetPath &&
              RegExp(r'smart_event_platform_scope_.+\.sqlite$')
                  .hasMatch(path.basename(entry.path)),
        )
        .cast<File>()
        .toList();
    sources.sort((a, b) => a.path.compareTo(b.path));

    for (final sourceFile in sources) {
      final sourceName = path.basename(sourceFile.path);
      final importMarkers = await _db.query(
        DatabaseConstants.deviceDatabaseImports,
        columns: ['status'],
        where: 'source_name = ?',
        whereArgs: [sourceName],
        limit: 1,
      );
      if (importMarkers.isNotEmpty &&
          importMarkers.single['status'] == 'imported') {
        continue;
      }

      Database? source;
      try {
        source = await openDatabase(
          sourceFile.path,
          readOnly: true,
          singleInstance: false,
        );
        final sourceTables = (await source.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
        )).map((row) => row['name'] as String).toSet();
        final rowsByTable = <String, List<Map<String, Object?>>>{};
        for (final table in _legacyImportOrder) {
          if (sourceTables.contains(table)) {
            rowsByTable[table] = await source.query(table);
          }
        }

        await _db.transaction((transaction) async {
          for (final table in _legacyImportOrder) {
            final rows = rowsByTable[table];
            if (rows == null || rows.isEmpty) continue;
            final escapedTable = '"${table.replaceAll('"', '""')}"';
            final columns = await transaction.rawQuery(
              'PRAGMA table_info($escapedTable)',
            );
            final primaryKeys =
                columns
                    .where((column) => (column['pk'] as int? ?? 0) > 0)
                    .toList()
                  ..sort(
                    (left, right) =>
                        (left['pk'] as int).compareTo(right['pk'] as int),
                  );
            if (primaryKeys.length != 1) {
              throw FormatException('Unsupported primary key in $table');
            }
            final primaryKey = primaryKeys.single['name'] as String;
            final targetColumns = columns
                .map((column) => column['name'] as String)
                .toSet();

            for (final sourceRow in rows) {
              if (!targetColumns.containsAll(sourceRow.keys)) {
                throw FormatException('Incompatible columns in $table');
              }
              final existing = await transaction.query(
                table,
                where: '"$primaryKey" = ?',
                whereArgs: [sourceRow[primaryKey]],
                limit: 1,
              );
              if (existing.isNotEmpty) {
                final targetRow = existing.single;
                final identical = sourceRow.entries.every(
                  (entry) => targetRow[entry.key] == entry.value,
                );
                if (!identical) {
                  throw FormatException('Conflicting records in $table');
                }
                continue;
              }
              await transaction.insert(table, sourceRow);
            }
          }
          final importedAt = DateTime.now().toUtc().toIso8601String();
          if (importMarkers.isEmpty) {
            await transaction.insert(DatabaseConstants.deviceDatabaseImports, {
              'source_name': sourceName,
              'status': 'imported',
              'details': '',
              'imported_at': importedAt,
            });
          } else {
            await transaction.update(
              DatabaseConstants.deviceDatabaseImports,
              {'status': 'imported', 'details': '', 'imported_at': importedAt},
              where: 'source_name = ?',
              whereArgs: [sourceName],
            );
          }
        });
      } catch (error) {
        final details = error is FormatException
            ? error.message
            : error.runtimeType.toString();
        final importedAt = DateTime.now().toUtc().toIso8601String();
        if (importMarkers.isEmpty) {
          await _db.insert(DatabaseConstants.deviceDatabaseImports, {
            'source_name': sourceName,
            'status': 'needs_review',
            'details': details,
            'imported_at': importedAt,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        } else {
          await _db.update(
            DatabaseConstants.deviceDatabaseImports,
            {
              'status': 'needs_review',
              'details': details,
              'imported_at': importedAt,
            },
            where: 'source_name = ?',
            whereArgs: [sourceName],
          );
        }
      } finally {
        await source?.close();
      }
    }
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

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) => _db.rawQuery(sql, arguments);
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
        case 9:
          await DatabaseSchema.createDeviceDatabaseImports(db);
          break;
        case 10:
          await DatabaseSchema.createAppSettings(db);
          final existingAdmins = await db.query(
            DatabaseConstants.users,
            columns: const ['id'],
            where: 'role = ?',
            whereArgs: const ['admin'],
            limit: 1,
          );
          if (existingAdmins.isNotEmpty) {
            await db.insert(DatabaseConstants.appSettings, {
              'key': DatabaseConstants.firstAdminSetupCompletedKey,
              'value': 'true',
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            });
          }
          break;
      }
    }
  }
}
