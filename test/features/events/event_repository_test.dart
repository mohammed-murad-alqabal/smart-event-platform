import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/features/events/data/repositories/event_repository_impl.dart';
import '../../../lib/features/events/data/models/event_model.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('يحفظ مستودع الفعاليات ويسترجعها ويحدثها ويحذفها', () async {
    final database = await openTestDatabase();
    await database.insert(
      DatabaseConstants.users,
      userValues(role: 'organizer'),
    );
    final repository = EventRepositoryImpl(database);
    final event = EventModel.fromMap(eventValues());

    await repository.save(event);
    expect((await repository.findById(event.id))?.title, 'فعالية اختبارية');
    expect((await repository.list(organizerId: 'user-1')), hasLength(1));

    await repository.update(event);
    await repository.delete(event.id);
    expect(await repository.findById(event.id), isNull);
  });
}
