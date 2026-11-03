import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../lib/app/local_app_data.dart';
import '../../../lib/core/database/database_constants.dart';
import '../../../lib/core/database/sqflite_local_database.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('ينتج أسماء مختلفة ومستقرة وآمنة لكل UID أو guest', () {
    const firstUid = 'firebase/user/with unsafe chars?';
    const secondUid = 'firebase/another-user';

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
    expect(firstName, isNot(contains(r'\')));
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

  test('لا يزرع بيانات العرض عند فتح نطاق جديد افتراضياً', () async {
    final scopeUid =
        'test-default-no-demo-${DateTime.now().microsecondsSinceEpoch}';
    final databaseName = SqfliteLocalDatabase.databaseNameForScope(scopeUid);
    final data = await LocalAppData.open(scopeUid: scopeUid);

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
        path.join(await getDatabasesPath(), databaseName),
      );
    }
  });

  test('يزرع بيانات العرض فقط عند طلب ذلك صراحةً', () async {
    final scopeUid =
        'test-explicit-demo-${DateTime.now().microsecondsSinceEpoch}';
    final databaseName = SqfliteLocalDatabase.databaseNameForScope(scopeUid);
    final data = await LocalAppData.open(scopeUid: scopeUid, seedDemo: true);

    try {
      expect(
        await data.database.query(DatabaseConstants.events, limit: 1),
        isNotEmpty,
      );
    } finally {
      await data.database.close();
      await databaseFactory.deleteDatabase(
        path.join(await getDatabasesPath(), databaseName),
      );
    }
  });
}
