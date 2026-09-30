import 'package:flutter_test/flutter_test.dart';

import '../../../lib/features/auth/data/repositories/auth_repository_impl.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('يسترجع المستخدم بالبريد ويحتفظ بدوره', () async {
    final database = await openTestDatabase();
    await database.insert(
      'users',
      userValues(id: 'organizer-1', role: 'organizer'),
    );

    final repository = AuthRepositoryImpl(database);
    final user = await repository.findByEmail('organizer-1@example.test');

    expect(user?.id, 'organizer-1');
    expect(user?.role, 'organizer');
  });

  test('يعيد null لبريد غير موجود', () async {
    final database = await openTestDatabase();
    final repository = AuthRepositoryImpl(database);

    expect(await repository.findByEmail('missing@example.test'), isNull);
  });
}
