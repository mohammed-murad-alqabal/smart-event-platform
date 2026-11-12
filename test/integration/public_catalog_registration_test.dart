import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/local_app_data.dart';
import '../../lib/core/database/database_constants.dart';
import '../../lib/features/events/domain/entities/event.dart';
import '../helpers/database_test_support.dart';

void main() {
  late LocalAppData data;
  late DateTime startsAt;

  setUp(() async {
    data = LocalAppData.testing(await openTestDatabase());
    startsAt = DateTime.now().toUtc().add(const Duration(days: 3));
  });

  Event publicEvent({
    String id = 'public-event-1',
    bool isPublished = true,
    int registeredCount = 2,
    int capacity = 20,
  }) => Event(
    id: id,
    organizerId: Event.publicCatalogOrganizerId,
    title: 'فعالية عامة',
    description: 'فعالية لاختبار الكتالوج',
    startsAt: startsAt,
    endsAt: startsAt.add(const Duration(hours: 2)),
    registrationClosesAt: startsAt.subtract(const Duration(hours: 1)),
    location: 'قاعة الاختبار',
    latitude: 24.7136,
    longitude: 46.6753,
    organizingEntity: 'جامعة الاختبار',
    purpose: 'تبادل المعرفة',
    objectives: const ['بناء شراكات'],
    targetAudience: 'الطلاب والباحثون',
    tracks: const ['الذكاء الاصطناعي'],
    country: 'السعودية',
    city: 'الرياض',
    capacity: capacity,
    registeredCount: registeredCount,
    isPublished: isPublished,
    status: 'active',
    createdAt: DateTime.now().toUtc(),
  );

  test(
    'caches only published catalog projections without adding outbox work',
    () async {
      await data.cachePublicEvents([publicEvent()]);

      final cached = await data.events.findById('public-event-1');
      expect(cached, isNotNull);
      expect(cached!.isPublicCatalogEvent, isTrue);
      expect(cached.isPublished, isTrue);
      expect(cached.registeredCount, 2);
      expect(cached.organizingEntity, 'جامعة الاختبار');
      expect(cached.objectives, ['بناء شراكات']);
      expect(cached.city, 'الرياض');
      expect(cached.latitude, 24.7136);
      expect(await data.syncQueue.pendingCount(), 0);

      await data.updateCachedPublicEventCount(
        eventId: cached.id,
        registeredCount: 7,
      );
      expect((await data.events.findById(cached.id))!.registeredCount, 7);

      await data.cachePublicEvents(const []);
      final hidden = await data.events.findById(cached.id);
      expect(hidden, isNotNull);
      expect(hidden!.isPublished, isFalse);
      expect(await data.syncQueue.pendingCount(), 0);
    },
  );

  test('materializes only a Firestore-confirmed public reservation in the participant scope', () async {
    await data.database.insert(
      DatabaseConstants.users,
      userValues(id: 'participant-1'),
    );
    await data.cachePublicEvents([publicEvent(registeredCount: 1)]);

    const nonce = 'client-generated-qr-nonce-0123456789abcdef';
    final ticket = await data.restorePublicRegistration(
      eventId: 'public-event-1',
      userId: 'participant-1',
      qrNonce: nonce,
      createdAt: DateTime.now().toUtc(),
    );

    expect(ticket.status, 'issued');
    expect(ticket.qrNonce, nonce);
    expect(ticket.registrationId, 'registration-public-event-1-participant-1');
    final operations = await data.syncQueue.pending();
    expect(
      operations.map((operation) => operation.entityType),
      containsAll(['registration', 'ticket']),
    );
    final payloads = operations.map(
      (operation) => jsonDecode(operation.payloadJson) as Map<String, dynamic>,
    );
    for (final payload in payloads) {
      final snapshot = payload['public_event_snapshot'] as Map<String, dynamic>;
      expect(snapshot['organizer_id'], Event.publicCatalogOrganizerId);
      expect(snapshot['objectives_json'], '["بناء شراكات"]');
      expect(snapshot['city'], 'الرياض');
      expect(snapshot['latitude'], 24.7136);
      expect(jsonEncode(payload), isNot(contains('real-organizer-uid')));
    }
  });

  test(
    'does not restore a reservation until its public event is cached',
    () async {
      await data.database.insert(
        DatabaseConstants.users,
        userValues(id: 'participant-2'),
      );
      await expectLater(
        data.restorePublicRegistration(
          eventId: 'missing-public-event',
          userId: 'participant-2',
          qrNonce: 'client-generated-qr-nonce-0123456789abcdef',
          createdAt: DateTime.now().toUtc(),
        ),
        throwsStateError,
      );
    },
  );

  test(
    'local capacity cache cannot reject a seat already confirmed by Firestore',
    () async {
      await data.database.insert(
        DatabaseConstants.users,
        userValues(id: 'local-user'),
      );
      await data.database.insert(
        DatabaseConstants.users,
        userValues(id: 'remote-user'),
      );
      await data.cachePublicEvents([publicEvent(capacity: 1)]);
      await data.registerForEvent(
        eventId: 'public-event-1',
        userId: 'local-user',
      );

      final confirmed = await data.registerForEvent(
        eventId: 'public-event-1',
        userId: 'remote-user',
        qrNonce: 'client-generated-qr-nonce-0123456789abcdef',
        remoteConfirmed: true,
      );

      expect(confirmed.status, 'issued');
      expect(confirmed.qrNonce, 'client-generated-qr-nonce-0123456789abcdef');
      expect(await data.activeRegistrationCount('public-event-1'), 2);
    },
  );
}
