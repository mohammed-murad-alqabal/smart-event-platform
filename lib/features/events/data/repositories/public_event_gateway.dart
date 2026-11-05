import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../domain/entities/event.dart';
import '../models/event_model.dart';

abstract interface class PublicEventGateway {
  Future<List<Event>> listPublishedEvents();
  Future<Event?> findPublishedEvent(String eventId);
  Future<int> registeredCount(String eventId);
  Future<PublicRegistration?> myRegistration({
    required String eventId,
    required String userId,
  });
  Future<PublicRegistration> register(String eventId);
  Future<int> cancel(String eventId);
  Future<OrganizerEventSummary> organizerSummary(String eventId);
  Future<void> publish(Event event, {required bool published});
}

final class PublicRegistration {
  const PublicRegistration({
    required this.registrationId,
    required this.status,
    required this.qrNonce,
    required this.createdAt,
    required this.registeredCount,
  });

  final String registrationId;
  final String status;
  final String qrNonce;
  final DateTime createdAt;
  final int registeredCount;

  bool get isActive => status == 'registered';
}

final class OrganizerEventSummary {
  const OrganizerEventSummary({
    required this.eventId,
    required this.capacity,
    required this.registeredCount,
    required this.remainingCapacity,
  });

  final String eventId;
  final int capacity;
  final int registeredCount;
  final int remainingCapacity;
}

final class FirebasePublicEventGateway implements PublicEventGateway {
  FirebasePublicEventGateway({
    required FirebaseFirestore firestore,
    required FirebaseFunctions functions,
  }) : _firestore = firestore,
       _functions = functions;

  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  static const _publicEvents = 'public_events';
  static const _registrations = 'public_event_registrations';

  @override
  Future<List<Event>> listPublishedEvents() async {
    const pageSize = 100;
    const maximumEvents = 10000;
    final events = <Event>[];
    DocumentSnapshot<Map<String, dynamic>>? cursor;
    while (true) {
      Query<Map<String, dynamic>> query = _firestore
          .collection(_publicEvents)
          .where('isPublished', isEqualTo: true)
          .limit(pageSize);
      if (cursor != null) query = query.startAfterDocument(cursor);
      final page = await query.get();
      events.addAll(page.docs.map(_eventFromDocument));
      if (page.docs.length < pageSize) break;
      if (events.length >= maximumEvents) {
        final nextPage = await _firestore
            .collection(_publicEvents)
            .where('isPublished', isEqualTo: true)
            .startAfterDocument(page.docs.last)
            .limit(1)
            .get();
        if (nextPage.docs.isNotEmpty) {
          throw StateError(
            'تجاوز الكتالوج الحد الآمن لجلب القوائم؛ لم يتم تحديث النسخة المحلية.',
          );
        }
        break;
      }
      cursor = page.docs.last;
    }
    events.sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return events;
  }

  @override
  Future<Event?> findPublishedEvent(String eventId) async {
    final snapshot = await _firestore
        .collection(_publicEvents)
        .doc(eventId)
        .get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null || data['isPublished'] != true) {
      return null;
    }
    return _eventFromData(snapshot.id, data);
  }

  @override
  Future<int> registeredCount(String eventId) async {
    final snapshot = await _firestore
        .collection(_publicEvents)
        .doc(eventId)
        .get();
    if (!snapshot.exists) throw StateError('الفعالية غير منشورة في الكتالوج.');
    final value = snapshot.data()?['registeredCount'];
    return value is num ? value.toInt() : 0;
  }

  @override
  Future<PublicRegistration?> myRegistration({
    required String eventId,
    required String userId,
  }) async {
    final registrationId = _registrationId(eventId, userId);
    final snapshot = await _firestore
        .collection(_registrations)
        .doc(registrationId)
        .get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    return PublicRegistration(
      registrationId: snapshot.id,
      status: data['status'] as String? ?? 'unknown',
      qrNonce: data['qrNonce'] as String? ?? '',
      createdAt: _date(data['createdAt']),
      registeredCount: (data['registeredCount'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<PublicRegistration> register(String eventId) async {
    final result = await _call('registerForPublicEvent', {
      'eventId': eventId,
      'requestId': _requestId(),
    });
    return PublicRegistration(
      registrationId: result['registrationId'] as String,
      status: result['status'] as String,
      qrNonce: result['qrNonce'] as String,
      createdAt: _date(result['createdAt']),
      registeredCount: (result['registeredCount'] as num).toInt(),
    );
  }

  @override
  Future<int> cancel(String eventId) async {
    final result = await _call('cancelPublicRegistration', {
      'eventId': eventId,
      'requestId': _requestId(),
    });
    return (result['registeredCount'] as num).toInt();
  }

  @override
  Future<OrganizerEventSummary> organizerSummary(String eventId) async {
    final result = await _call('getOrganizerEventSummary', {
      'eventId': eventId,
    });
    return OrganizerEventSummary(
      eventId: result['eventId'] as String,
      capacity: (result['capacity'] as num).toInt(),
      registeredCount: (result['registeredCount'] as num).toInt(),
      remainingCapacity: (result['remainingCapacity'] as num).toInt(),
    );
  }

  @override
  Future<void> publish(Event event, {required bool published}) async {
    await _call('publishPublicEvent', {
      'isPublished': published,
      'event': {
        'id': event.id,
        'title': event.title,
        'description': event.description,
        'startsAt': event.startsAt.toUtc().toIso8601String(),
        'endsAt': event.endsAt.toUtc().toIso8601String(),
        'registrationClosesAt': event.registrationClosesAt
            ?.toUtc()
            .toIso8601String(),
        'location': event.location,
        'capacity': event.capacity,
        'eventType': event.eventType,
        'roomCount': event.roomCount,
        'qrEnabled': event.qrEnabled,
        'publicRegistrationEnabled': event.publicRegistrationEnabled,
        'status': event.status,
        'createdAt': event.createdAt.toUtc().toIso8601String(),
      },
    });
  }

  Event _eventFromDocument(QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
      _eventFromData(doc.id, doc.data());

  Event _eventFromData(String id, Map<String, dynamic> data) => EventModel(
    id: id,
    organizerId: Event.publicCatalogOrganizerId,
    title: data['title'] as String? ?? '',
    description: data['description'] as String? ?? '',
    startsAt: _date(data['startsAt']),
    endsAt: _date(data['endsAt']),
    registrationClosesAt: data['registrationClosesAt'] == null
        ? null
        : _date(data['registrationClosesAt']),
    location: data['location'] as String? ?? '',
    latitude: (data['latitude'] as num?)?.toDouble(),
    longitude: (data['longitude'] as num?)?.toDouble(),
    capacity: (data['capacity'] as num?)?.toInt() ?? 0,
    eventType: data['eventType'] as String? ?? Event.defaultEventType,
    roomCount: (data['roomCount'] as num?)?.toInt() ?? Event.defaultRoomCount,
    qrEnabled: data['qrEnabled'] as bool? ?? Event.defaultQrEnabled,
    publicRegistrationEnabled:
        data['publicRegistrationEnabled'] as bool? ?? false,
    registeredCount: (data['registeredCount'] as num?)?.toInt() ?? 0,
    isPublished: data['isPublished'] as bool? ?? false,
    status: data['status'] as String? ?? 'draft',
    createdAt: _date(data['createdAt']),
  );

  Future<Map<String, dynamic>> _call(
    String name,
    Map<String, Object?> data,
  ) async {
    final response = await _functions.httpsCallable(name).call(data);
    final value = response.data;
    if (value is! Map) {
      throw StateError('استجابة غير صالحة من خدمة الفعاليات.');
    }
    return Map<String, dynamic>.from(value);
  }

  static String _registrationId(String eventId, String userId) =>
      'registration-$eventId-$userId';

  static String _requestId() {
    final random = Random.secure();
    return '${DateTime.now().microsecondsSinceEpoch}-${random.nextInt(1 << 32)}';
  }

  static DateTime _date(Object? value) => switch (value) {
    Timestamp value => value.toDate().toUtc(),
    DateTime value => value.toUtc(),
    String value => DateTime.parse(value).toUtc(),
    _ => throw const FormatException('تاريخ غير صالح في سجل الفعالية.'),
  };
}
