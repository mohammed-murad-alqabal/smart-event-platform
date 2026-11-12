import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;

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

/// Spark-compatible catalog access through the authenticated Firestore SDK.
///
/// Reservation and cancellation are client transactions, but they are safe
/// only with the matching, reviewed Firestore Rules deployed. Rules bind every
/// aggregate-counter change to the caller's deterministic private registration
/// document through getAfter(). The app defaults the feature off until then.
final class FirebasePublicEventGateway implements PublicEventGateway {
  FirebasePublicEventGateway({
    required FirebaseFirestore firestore,
    required firebase_auth.FirebaseAuth auth,
  }) : _firestore = firestore,
       _auth = auth;

  final FirebaseFirestore _firestore;
  final firebase_auth.FirebaseAuth _auth;

  static const _publicEvents = 'public_events';
  static const _registrations = 'registrations';
  static const _eventControl = 'public_event_control';
  static const _users = 'users';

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
        .doc(_validateEventId(eventId))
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
        .doc(_validateEventId(eventId))
        .get();
    if (!snapshot.exists) throw StateError('الفعالية غير منشورة في الكتالوج.');
    return _int(snapshot.data()?['registeredCount']);
  }

  @override
  Future<PublicRegistration?> myRegistration({
    required String eventId,
    required String userId,
  }) async {
    final uid = _requireUid();
    if (uid != userId) {
      throw StateError('لا يمكن قراءة تسجيل مستخدم آخر.');
    }
    final safeEventId = _validateEventId(eventId);
    final registration = await _registrationRef(safeEventId, uid).get();
    final data = registration.data();
    if (!registration.exists || data == null) return null;
    return _registrationFromData(data, _int(data['registeredCount']));
  }

  @override
  Future<PublicRegistration> register(String eventId) async {
    final uid = _requireUid();
    final safeEventId = _validateEventId(eventId);
    final eventRef = _firestore.collection(_publicEvents).doc(safeEventId);
    final registrationRef = _registrationRef(safeEventId, uid);
    // Firestore can retry the transaction callback after contention. Keep the
    // QR value stable; timestamp transforms are assigned by Firestore.
    // This nonce is client-generated, not a trusted server credential. Public
    // cross-account QR check-in remains unsupported without a trusted service.
    final qrNonce = _newNonce();

    int registeredCount;
    try {
      registeredCount = await _firestore.runTransaction<int>((
        transaction,
      ) async {
        final eventSnapshot = await transaction.get(eventRef);
        final registrationSnapshot = await transaction.get(registrationRef);
        if (!eventSnapshot.exists) {
          throw StateError('الفعالية غير منشورة في الكتالوج.');
        }
        final event = eventSnapshot.data()!;
        final currentCount = _int(event['registeredCount']);
        if (registrationSnapshot.exists &&
            registrationSnapshot.data()?['status'] == 'registered') {
          return currentCount;
        }
        _ensureRegistrationOpen(event);
        final capacity = _int(event['capacity']);
        if (currentCount >= capacity) throw StateError('اكتملت سعة الفعالية.');
        if (registrationSnapshot.exists &&
            registrationSnapshot.data()?['status'] != 'cancelled') {
          throw StateError('حالة التسجيل لا تسمح بإعادة الحجز.');
        }

        final nextCount = currentCount + 1;
        transaction.update(eventRef, {
          'registeredCount': nextCount,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        transaction.set(registrationRef, {
          'eventId': safeEventId,
          'userUid': uid,
          'status': 'registered',
          'qrNonce': qrNonce,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'registeredCount': nextCount,
        });
        return nextCount;
      });
    } catch (error, stackTrace) {
      try {
        final latestRegistration = await registrationRef.get();
        final latestData = latestRegistration.data();
        if (latestRegistration.exists &&
            latestData != null &&
            latestData['status'] == 'registered') {
          final latestEvent = await eventRef.get();
          return _registrationFromData(
            latestData,
            _int(latestEvent.data()?['registeredCount']),
          );
        }
      } catch (_) {
        // Preserve the transaction error if recovery reads are unavailable.
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
    final confirmedSnapshot = await registrationRef.get();
    final registration = confirmedSnapshot.data();
    if (!confirmedSnapshot.exists ||
        registration == null ||
        registration['status'] != 'registered') {
      throw StateError('تعذر استعادة الحجز المؤكد من Firestore.');
    }
    return _registrationFromData(registration, registeredCount);
  }

  @override
  Future<int> cancel(String eventId) async {
    final uid = _requireUid();
    final safeEventId = _validateEventId(eventId);
    final eventRef = _firestore.collection(_publicEvents).doc(safeEventId);
    final registrationRef = _registrationRef(safeEventId, uid);
    return _firestore.runTransaction((transaction) async {
      final eventSnapshot = await transaction.get(eventRef);
      final registrationSnapshot = await transaction.get(registrationRef);
      if (!eventSnapshot.exists || !registrationSnapshot.exists) {
        throw StateError('لا يوجد تسجيل سحابي لهذا الحساب.');
      }
      final event = eventSnapshot.data()!;
      final registration = registrationSnapshot.data()!;
      final currentCount = _int(event['registeredCount']);
      final status = registration['status'];
      if (status == 'cancelled') return currentCount;
      if (status == 'used') {
        throw StateError('لا يمكن إلغاء تسجيل استُخدمت تذكرته.');
      }
      if (status != 'registered') {
        throw StateError('حالة التسجيل لا تسمح بالإلغاء.');
      }
      if (currentCount < 1) {
        throw StateError('تعذر التحقق من عداد المقاعد؛ لم يُلغَ التسجيل.');
      }
      final nextCount = currentCount - 1;
      transaction.update(eventRef, {
        'registeredCount': nextCount,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.update(registrationRef, {
        'status': 'cancelled',
        'qrNonce': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
        'registeredCount': nextCount,
      });
      return nextCount;
    });
  }

  @override
  Future<OrganizerEventSummary> organizerSummary(String eventId) async {
    final uid = _requireUid();
    final safeEventId = _validateEventId(eventId);
    final eventSnapshot = await _firestore
        .collection(_publicEvents)
        .doc(safeEventId)
        .get();
    final controlSnapshot = await _firestore
        .collection(_eventControl)
        .doc(safeEventId)
        .get();
    if (!eventSnapshot.exists || !controlSnapshot.exists) {
      throw StateError('لا يوجد نشر سحابي مؤكد لهذه الفعالية.');
    }
    if (controlSnapshot.data()?['ownerUid'] != uid) {
      throw StateError('لا تملك صلاحية عرض إجمالي هذه الفعالية.');
    }
    final event = eventSnapshot.data()!;
    final capacity = _int(event['capacity']);
    final count = _int(event['registeredCount']);
    return OrganizerEventSummary(
      eventId: safeEventId,
      capacity: capacity,
      registeredCount: count,
      remainingCapacity: max(0, capacity - count),
    );
  }

  @override
  Future<void> publish(Event event, {required bool published}) async {
    final uid = _requireUid();
    final eventId = _validateEventId(event.id);
    if (published && event.status != 'active') {
      throw StateError('فعّل الفعالية قبل نشرها في الكتالوج.');
    }
    final eventRef = _firestore.collection(_publicEvents).doc(eventId);
    final controlRef = _firestore.collection(_eventControl).doc(eventId);
    final userRef = _firestore.collection(_users).doc(uid);

    await _firestore.runTransaction((transaction) async {
      final userSnapshot = await transaction.get(userRef);
      final eventSnapshot = await transaction.get(eventRef);
      final controlSnapshot = await transaction.get(controlRef);
      if (!userSnapshot.exists || userSnapshot.data()?['role'] != 'organizer') {
        throw StateError('يلزم دور منظم معتمد لإدارة النشر السحابي.');
      }
      if (controlSnapshot.exists &&
          controlSnapshot.data()?['ownerUid'] != uid) {
        throw StateError('لا تملك هذه الفعالية المنشورة.');
      }
      if (eventSnapshot.exists && !controlSnapshot.exists) {
        throw StateError('لا يمكن تبني مستند كتالوج لا يملك سجلاً موثوقاً.');
      }
      final existing = eventSnapshot.data();
      final registeredCount = _int(existing?['registeredCount']);
      if (event.capacity < registeredCount) {
        throw StateError('لا يمكن خفض السعة دون عدد التسجيلات المؤكدة.');
      }
      final createdAt = existing?['createdAt'] is Timestamp
          ? existing!['createdAt'] as Timestamp
          : FieldValue.serverTimestamp();
      transaction.set(eventRef, {
        'id': eventId,
        'title': event.title.trim(),
        'description': event.description.trim(),
        'startsAt': Timestamp.fromDate(event.startsAt.toUtc()),
        'endsAt': Timestamp.fromDate(event.endsAt.toUtc()),
        'registrationClosesAt': event.registrationClosesAt == null
            ? null
            : Timestamp.fromDate(event.registrationClosesAt!.toUtc()),
        'location': event.location.trim(),
        'latitude': event.latitude,
        'longitude': event.longitude,
        'organizingEntity': event.organizingEntity.trim(),
        'purpose': event.purpose.trim(),
        'objectives': _normalizedTextList(event.objectives),
        'targetAudience': event.targetAudience.trim(),
        'tracks': _normalizedTextList(event.tracks),
        'country': event.country.trim(),
        'city': event.city.trim(),
        'capacity': event.capacity,
        'eventType': event.eventType,
        'roomCount': event.roomCount,
        'qrEnabled': event.qrEnabled,
        'publicRegistrationEnabled': event.publicRegistrationEnabled,
        'status': event.status,
        'isPublished': published,
        'registeredCount': registeredCount,
        'createdAt': createdAt,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (!controlSnapshot.exists) {
        transaction.set(controlRef, {
          'eventId': eventId,
          'ownerUid': uid,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } else if (!published &&
          controlSnapshot.data()?['sessionAttachmentsEnabled'] == true) {
        transaction.update(controlRef, {
          'sessionAttachmentsEnabled': false,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  CollectionReference<Map<String, dynamic>> _registrationCollection(
    String eventId,
  ) => _firestore
      .collection(_publicEvents)
      .doc(eventId)
      .collection(_registrations);

  DocumentReference<Map<String, dynamic>> _registrationRef(
    String eventId,
    String uid,
  ) => _registrationCollection(eventId).doc(uid);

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
    organizingEntity: data['organizingEntity'] as String? ?? '',
    purpose: data['purpose'] as String? ?? '',
    objectives: _readTextList(data['objectives']),
    targetAudience: data['targetAudience'] as String? ?? '',
    tracks: _readTextList(data['tracks']),
    country: data['country'] as String? ?? '',
    city: data['city'] as String? ?? '',
    capacity: _int(data['capacity']),
    eventType: data['eventType'] as String? ?? Event.defaultEventType,
    roomCount: _int(data['roomCount'], fallback: Event.defaultRoomCount),
    qrEnabled: data['qrEnabled'] as bool? ?? Event.defaultQrEnabled,
    publicRegistrationEnabled:
        data['publicRegistrationEnabled'] as bool? ?? false,
    registeredCount: _int(data['registeredCount']),
    isPublished: data['isPublished'] as bool? ?? false,
    status: data['status'] as String? ?? 'draft',
    createdAt: _date(data['createdAt']),
  );

  PublicRegistration _registrationFromData(
    Map<String, dynamic> data,
    int registeredCount,
  ) => PublicRegistration(
    registrationId: _localRegistrationId(
      data['eventId'] as String,
      data['userUid'] as String,
    ),
    status: data['status'] as String? ?? 'unknown',
    qrNonce: data['qrNonce'] as String? ?? '',
    createdAt: _date(data['createdAt']),
    registeredCount: registeredCount,
  );

  String _requireUid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('يجب تسجيل الدخول بحساب Firebase لتنفيذ هذه العملية.');
    }
    return uid;
  }

  static String _validateEventId(String eventId) {
    if (eventId.trim().isEmpty || eventId.contains('/')) {
      throw ArgumentError.value(eventId, 'eventId', 'معرّف فعالية غير صالح.');
    }
    return eventId;
  }

  static String _localRegistrationId(String eventId, String uid) =>
      'registration-$eventId-$uid';

  static List<String> _normalizedTextList(Iterable<String> values) => values
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toSet()
      .toList(growable: false);

  static List<String> _readTextList(Object? value) {
    if (value is! List) return const [];
    return _normalizedTextList(value.whereType<String>());
  }

  static int _int(Object? value, {int fallback = 0}) =>
      value is num ? value.toInt() : fallback;

  static String _newNonce() {
    final random = Random.secure();
    return base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256)));
  }

  static void _ensureRegistrationOpen(Map<String, dynamic> event) {
    if (event['isPublished'] != true ||
        event['publicRegistrationEnabled'] != true ||
        event['status'] != 'active') {
      throw StateError('التسجيل غير مفتوح لهذه الفعالية.');
    }
    final now = DateTime.now().toUtc();
    final startsAt = _date(event['startsAt']);
    if (!startsAt.isAfter(now)) {
      throw StateError('أُغلق التسجيل لأن الفعالية بدأت.');
    }
    final closesAt = event['registrationClosesAt'];
    if (closesAt != null && !_date(closesAt).isAfter(now)) {
      throw StateError('أُغلق التسجيل لهذه الفعالية.');
    }
  }

  static DateTime _date(Object? value) => switch (value) {
    Timestamp value => value.toDate().toUtc(),
    DateTime value => value.toUtc(),
    String value => DateTime.parse(value).toUtc(),
    _ => throw const FormatException('تاريخ غير صالح في سجل الفعالية.'),
  };
}
