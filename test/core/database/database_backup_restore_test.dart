import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/core/database/sqflite_local_database.dart';
import '../../helpers/database_test_support.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('ينشئ نسخة سليمة ويعيد البيانات من نسخة احتياطية', () async {
    final directory = await Directory.systemTemp.createTemp('database-backup-');
    final databasePath = '${directory.path}/smart_event_platform_source.sqlite';
    final backupDirectory = Directory('${directory.path}/backups');
    final database = SqfliteLocalDatabase(databasePath: databasePath);

    try {
      await database.open();
      await database.insert(
        DatabaseConstants.users,
        userValues(id: 'backup-user'),
      );

      final backupPath = await database.createBackup(backupDirectory);
      await database.update(
        DatabaseConstants.users,
        {'name': 'تغيرت بعد النسخة'},
        where: 'id = ?',
        whereArgs: ['backup-user'],
      );

      await database.restoreBackup(File(backupPath));
      final restored = await database.findById(
        DatabaseConstants.users,
        'backup-user',
      );
      expect(restored?['name'], 'مستخدم اختبار');
    } finally {
      await database.close();
      await directory.delete(recursive: true);
    }
  });

  test('لا يستبدل قاعدة مفتوحة بملف نسخ تالف ويحافظ على البيانات', () async {
    final directory = await Directory.systemTemp.createTemp(
      'database-bad-backup-',
    );
    final databasePath = '${directory.path}/smart_event_platform_source.sqlite';
    final database = SqfliteLocalDatabase(databasePath: databasePath);
    final badBackup = File('${directory.path}/bad.sqlite');

    try {
      await database.open();
      await database.insert(
        DatabaseConstants.users,
        userValues(id: 'stable-user'),
      );
      await badBackup.writeAsBytes([1, 2, 3], flush: true);

      await expectLater(database.restoreBackup(badBackup), throwsA(anything));
      expect(
        await database.findById(DatabaseConstants.users, 'stable-user'),
        isNotNull,
      );
    } finally {
      await database.close();
      await directory.delete(recursive: true);
    }
  });

  test('يرفض SQLite سليماً بلا مخطط منصة بدل استبدال قاعدة نشطة', () async {
    final directory = await Directory.systemTemp.createTemp(
      'database-unrelated-backup-',
    );
    final databasePath = '${directory.path}/smart_event_platform_source.sqlite';
    final unrelatedPath = '${directory.path}/unrelated.sqlite';
    final database = SqfliteLocalDatabase(databasePath: databasePath);

    try {
      await database.open();
      await database.insert(
        DatabaseConstants.users,
        userValues(id: 'stable-user'),
      );

      final unrelated = await openDatabase(
        unrelatedPath,
        version: 1,
        onCreate: (db, _) async {
          await db.execute('CREATE TABLE unrelated(id TEXT PRIMARY KEY)');
          await db.execute('INSERT INTO unrelated(id) VALUES (\'x\')');
        },
      );
      await unrelated.close();

      await expectLater(
        database.restoreBackup(File(unrelatedPath)),
        throwsA(
          predicate<Object>(
            (error) => error.toString().contains('مخطط قاعدة بيانات المنصة'),
          ),
        ),
      );
      expect(
        await database.findById(DatabaseConstants.users, 'stable-user'),
        isNotNull,
      );
    } finally {
      await database.close();
      await directory.delete(recursive: true);
    }
  });
}
