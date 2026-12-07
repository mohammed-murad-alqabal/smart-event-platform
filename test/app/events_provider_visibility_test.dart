import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/local_app_data.dart';
import '../../lib/core/database/database_constants.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../helpers/database_test_support.dart';

void main() {
  test('يقيّد البحث عن الفعاليات حسب الدور والنشر والملكية', () async {
    final database = await openTestDatabase();
    final data = LocalAppData.testing(database);
    for (final (id, role) in [
      ('owner-a', 'organizer'),
      ('owner-b', 'organizer'),
      ('participant-a', 'participant'),
      ('admin-a', 'admin'),
    ]) {
      await database.insert(
        DatabaseConstants.users,
        userValues(id: id, role: role),
      );
    }
    await database.insert(
      DatabaseConstants.events,
      eventValues(id: 'public-a', organizerId: 'owner-a'),
    );
    await database.insert(
      DatabaseConstants.events,
      eventValues(id: 'draft-a', organizerId: 'owner-a')..['is_published'] = 0,
    );
    await database.insert(
      DatabaseConstants.events,
      eventValues(id: 'public-b', organizerId: 'owner-b'),
    );

    Future<List<String>> visibleEventIds(String id, String role) async {
      final user = User(
        id: id,
        name: 'مستخدم',
        email: '$id@example.test',
        role: role,
        createdAt: DateTime.utc(2026, 1, 1),
      );
      final container = ProviderContainer(
        overrides: [
          localAppDataProvider.overrideWith((ref) async => data),
          currentUserProvider.overrideWith((ref) async => user),
        ],
      );
      addTearDown(container.dispose);
      return (await container.read(eventsProvider.future))
          .map((event) => event.id)
          .toList();
    }

    expect(
      await visibleEventIds('participant-a', 'participant'),
      unorderedEquals(['public-a', 'public-b']),
    );
    expect(
      await visibleEventIds('owner-a', 'organizer'),
      unorderedEquals(['public-a', 'draft-a']),
    );
    expect(
      await visibleEventIds('admin-a', 'admin'),
      unorderedEquals(['public-a', 'draft-a', 'public-b']),
    );
  });
}
