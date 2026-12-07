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

  test(
    'يعيد محاولة needs_review بعد حل التعارض ولا يستبدل سجل الهدف',
    () async {
      final directory = await Directory.systemTemp.createTemp('legacy-import-');
      final targetPath = '${directory.path}/device.sqlite';
      final sourcePath =
          '${directory.path}/smart_event_platform_scope_legacy.sqlite';
      final source = SqfliteLocalDatabase(databasePath: sourcePath);
      await source.open();
      await source.insert(
        DatabaseConstants.users,
        userValues(id: 'legacy-user')..['name'] = 'اسم من النسخة القديمة',
      );
      await source.close();

      final target = SqfliteLocalDatabase(databasePath: targetPath);
      await target.open();
      await target.insert(
        DatabaseConstants.users,
        userValues(id: 'legacy-user')..['name'] = 'اسم محلي متعارض',
      );
      await target.close();

      final firstAttempt = SqfliteLocalDatabase(
        databasePath: targetPath,
        legacyImportDirectory: directory,
      );
      await firstAttempt.open();
      expect(
        (await firstAttempt.findById(
          DatabaseConstants.users,
          'legacy-user',
        ))?['name'],
        'اسم محلي متعارض',
      );
      final review = await firstAttempt.query(
        DatabaseConstants.deviceDatabaseImports,
        where: 'source_name = ?',
        whereArgs: ['smart_event_platform_scope_legacy.sqlite'],
        limit: 1,
      );
      expect(review.single['status'], 'needs_review');
      await firstAttempt.close();

      final resolvedTarget = SqfliteLocalDatabase(databasePath: targetPath);
      await resolvedTarget.open();
      await resolvedTarget.update(
        DatabaseConstants.users,
        {'name': 'اسم من النسخة القديمة'},
        where: 'id = ?',
        whereArgs: ['legacy-user'],
      );
      await resolvedTarget.close();

      final retry = SqfliteLocalDatabase(
        databasePath: targetPath,
        legacyImportDirectory: directory,
      );
      await retry.open();
      final imported = await retry.query(
        DatabaseConstants.deviceDatabaseImports,
        where: 'source_name = ?',
        whereArgs: ['smart_event_platform_scope_legacy.sqlite'],
        limit: 1,
      );
      expect(imported.single['status'], 'imported');
      expect(imported.single['details'], '');
      expect(
        (await retry.findById(DatabaseConstants.users, 'legacy-user'))?['name'],
        'اسم من النسخة القديمة',
      );
      await retry.close();
      await directory.delete(recursive: true);
    },
  );
}
