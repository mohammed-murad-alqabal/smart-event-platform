import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../lib/app/local_app_data.dart';
import '../../../lib/core/database/database_constants.dart';
import '../../../lib/core/database/sqflite_local_database.dart';
import '../../helpers/database_test_support.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('ينتج أسماء آمنة وثابتة لنطاقات SQLite القديمة', () {
    const firstUid = 'local/user/with unsafe chars?';
    const secondUid = 'local/another-user';

    final firstName = SqfliteLocalDatabase.databaseNameForScope(firstUid);
    final secondName = SqfliteLocalDatabase.databaseNameForScope(secondUid);
    final guestName = SqfliteLocalDatabase.databaseNameForScope(null);

    expect(firstName, SqfliteLocalDatabase.databaseNameForScope(firstUid));
    expect(firstName, isNot(secondName));
    expect(firstName, isNot(guestName));
    expect(secondName, isNot(guestName));
    expect(
      firstName,
      matches(RegExp(r'^smart_event_platform_scope_[A-Za-z0-9_-]+\.sqlite$')),
    );
    expect(firstName, isNot(contains('/')));
    expect(firstName, isNot(contains(r'\\')));
    expect(firstName, isNot(contains('..')));
    expect(guestName, isNot(equals(DatabaseConstants.databaseName)));
  });

  test('يرفض اسم قاعدة مخصصاً غير آمن أو خلطه مع مسار مخصص', () {
    expect(
      () => SqfliteLocalDatabase(databaseName: '../shared.sqlite'),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      () => SqfliteLocalDatabase(
        databasePath: ':memory:',
        databaseName: 'scoped.sqlite',
      ),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('لا يزرع بيانات العرض عند فتح قاعدة اختبار مؤقتة افتراضياً', () async {
    final name = 'test-no-demo-${DateTime.now().microsecondsSinceEpoch}.sqlite';
    final data = await LocalAppData.openForTesting(databaseName: name);

    try {
      expect(
        await data.database.query(DatabaseConstants.events, limit: 1),
        isEmpty,
      );
      expect(
        await data.database.query(DatabaseConstants.users, limit: 1),
        isEmpty,
      );
    } finally {
      await data.database.close();
      await databaseFactory.deleteDatabase(
        path.join(await getDatabasesPath(), name),
      );
    }
  });

  test(
    'يزرع بيانات العرض في قاعدة اختبار مؤقتة فقط عند الطلب الصريح',
    () async {
      final name = 'test-demo-${DateTime.now().microsecondsSinceEpoch}.sqlite';
      final data = await LocalAppData.openForTesting(
        databaseName: name,
        seedDemo: true,
      );

      try {
        expect(
          await data.database.query(DatabaseConstants.events, limit: 1),
          isNotEmpty,
        );
      } finally {
        await data.database.close();
        await databaseFactory.deleteDatabase(
          path.join(await getDatabasesPath(), name),
        );
      }
    },
  );

  test('تتعايش حسابات محلية متعددة في قاعدة SQLite مشتركة واحدة', () async {
    final database = await openTestDatabase();
    final data = LocalAppData.testing(database);

    await database.insert(DatabaseConstants.users, userValues(id: 'local-a'));
    await database.insert(DatabaseConstants.users, userValues(id: 'local-b'));

    expect((await data.findUserByEmail('local-a@example.test'))?.id, 'local-a');
    expect((await data.findUserByEmail('local-b@example.test'))?.id, 'local-b');
    expect(
      await database.query(DatabaseConstants.users, columns: ['id'], limit: 10),
      hasLength(2),
    );
  });
}
