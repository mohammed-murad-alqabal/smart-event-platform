import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/local_app_data.dart';
import '../../lib/core/database/database_constants.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../../lib/features/events/data/repositories/public_event_gateway.dart';
import '../../lib/features/events/domain/entities/event.dart';
import '../helpers/database_test_support.dart';

final _participant = User(
  id: 'spark-participant',
  name: 'مشارك محلي',
  email: 'participant@example.test',
  role: 'participant',
  createdAt: DateTime.utc(2026, 1, 1),
);

class _CountingPublicEventGateway implements PublicEventGateway {
  int listPublishedCalls = 0;
  int registerCalls = 0;
  int cancelCalls = 0;

  @override
  Future<List<Event>> listPublishedEvents() async {
    listPublishedCalls++;
    return const [];
  }

  @override
  Future<PublicRegistration> register(String eventId) async {
    registerCalls++;
    throw StateError('Unexpected callable invocation.');
  }

  @override
  Future<int> cancel(String eventId) async {
    cancelCalls++;
    throw StateError('Unexpected callable invocation.');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Event _publicEvent(String id, DateTime startsAt) => Event(
  id: id,
  organizerId: Event.publicCatalogOrganizerId,
  title: 'فعالية عامة',
  description: 'اختبار وضع Spark',
  startsAt: startsAt,
  endsAt: startsAt.add(const Duration(hours: 2)),
  location: 'قاعة الاختبار',
  capacity: 20,
  publicRegistrationEnabled: true,
  isPublished: true,
  status: 'active',
  createdAt: DateTime.utc(2026, 1, 1),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'public catalog backend is disabled unless explicitly build-enabled',
    () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(publicCatalogBackendEnabledProvider), isFalse);
    },
  );

  test(
    'Spark mode lists local events without querying the remote catalog',
    () async {
      final data = LocalAppData.testing(await openTestDatabase());
      addTearDown(data.database.close);
      final gateway = _CountingPublicEventGateway();
      final container = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWith((ref) async => _participant),
          localAppDataProvider.overrideWith((ref) async => data),
          publicEventGatewayProvider.overrideWithValue(gateway),
        ],
      );
      addTearDown(container.dispose);

      final events = await container.read(eventsProvider.future);

      expect(events, isEmpty);
      expect(gateway.listPublishedCalls, 0);
    },
  );

  test(
    'Spark mode blocks public booking and cancellation before callables',
    () async {
      final data = LocalAppData.testing(await openTestDatabase());
      addTearDown(data.database.close);
      await data.database.insert(
        DatabaseConstants.users,
        userValues(id: _participant.id),
      );
      final startsAt = DateTime.now().toUtc().add(const Duration(days: 3));
      final bookingEvent = _publicEvent('public-booking', startsAt);
      final cancellationEvent = _publicEvent('public-cancellation', startsAt);
      await data.cachePublicEvents([bookingEvent, cancellationEvent]);
      await data.restorePublicRegistration(
        eventId: cancellationEvent.id,
        userId: _participant.id,
        qrNonce: 'server-issued-qr-nonce-0123456789abcdef',
        createdAt: DateTime.now().toUtc(),
      );

      final gateway = _CountingPublicEventGateway();
      final container = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWith((ref) async => _participant),
          localAppDataProvider.overrideWith((ref) async => data),
          publicEventGatewayProvider.overrideWithValue(gateway),
        ],
      );
      addTearDown(container.dispose);

      final bookingProvider = registrationControllerProvider(bookingEvent.id);
      final bookingController = container.read(bookingProvider.notifier);
      await container.read(bookingProvider.future);
      await bookingController.register();
      expect(container.read(bookingProvider).hasError, isTrue);
      expect(
        container.read(bookingProvider).error.toString(),
        contains('لم يتم تأكيد أي مقعد'),
      );

      final cancellationProvider = registrationControllerProvider(
        cancellationEvent.id,
      );
      final cancellationController = container.read(
        cancellationProvider.notifier,
      );
      await container.read(cancellationProvider.future);
      await cancellationController.cancel();
      expect(container.read(cancellationProvider).hasError, isTrue);
      expect(
        container.read(cancellationProvider).error.toString(),
        contains('لم يُرسل أي تغيير'),
      );

      expect(gateway.registerCalls, 0);
      expect(gateway.cancelCalls, 0);
    },
  );
}
