import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:firebase_core/firebase_core.dart';
import 'package:sqflite/sqflite.dart';

import '../database/database_constants.dart';
import '../database/local_database.dart';
import '../../features/auth/domain/entities/user.dart';
import '../../features/events/data/models/event_model.dart';
import '../../features/events/domain/entities/event.dart';
import '../../features/program/data/models/session_model.dart';
import '../../features/program/domain/entities/session.dart';
import 'cloud_outbox_service.dart';

final class CloudSyncFailure implements Exception {
  const CloudSyncFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

final class CloudSyncService {
  const CloudSyncService(this.database);
  final LocalDatabase database;

  bool _cloudUserMatches(User user) {
    if (Firebase.apps.isEmpty) return false;
    return firebase_auth.FirebaseAuth.instance.currentUser?.uid == user.id;
  }

  Future<void> syncAll({required User user}) async {
    if (!_cloudUserMatches(user)) return;
    final firestore = FirebaseFirestore.instance;
    await CloudOutboxService(database).drain(uid: user.id);
    await _pushProfile(firestore, user);
    await _pushAccountData(firestore, user);
    await _pullPublicEvents(firestore);
  }

  Future<void> _pushProfile(FirebaseFirestore firestore, User user) async {
    await firestore.collection('users').doc(user.id).set({
      'name': user.name,
      'phone': user.phone,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> _pushAccountData(FirebaseFirestore firestore, User user) async {
    final account = firestore.collection('accounts').doc(user.id);
    final registrations = await database.query(
      DatabaseConstants.registrations,
      where: 'user_id = ?',
      whereArgs: [user.id],
    );
    if (registrations.isEmpty) return;
    final batch = firestore.batch();
    for (final registration in registrations) {
      final registrationId = registration['id']! as String;
      batch.set(account.collection('registrations').doc(registrationId), {
        ...registration,
        'syncedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      final tickets = await database.query(
        DatabaseConstants.tickets,
        where: 'registration_id = ?',
        whereArgs: [registrationId],
        limit: 1,
      );
      if (tickets.isNotEmpty) {
        final ticket = tickets.first;
        batch.set(account.collection('tickets').doc(ticket['id']! as String), {
          ...ticket,
          'syncedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        final attendance = await database.query(
          DatabaseConstants.attendance,
          where: 'ticket_id = ?',
          whereArgs: [ticket['id']],
        );
        for (final record in attendance) {
          batch.set(
            account.collection('attendance').doc(record['id']! as String),
            {...record, 'syncedAt': FieldValue.serverTimestamp()},
            SetOptions(merge: true),
          );
        }
      }
    }
    await batch.commit();
  }

  Future<void> _pullPublicEvents(FirebaseFirestore firestore) async {
    final snapshot = await firestore
        .collection('public_events')
        .where('isPublished', isEqualTo: true)
        .get();

    await database.transaction((tx) async {
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final event = _eventFromDoc(doc.id, data);
        if (event == null) continue;
        await tx.insert(
          DatabaseConstants.events,
          EventModel.fromEntity(event).toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        final sessions = await firestore
            .collection('public_sessions')
            .where('eventId', isEqualTo: doc.id)
            .get();
        for (final sessionDoc in sessions.docs) {
          final session = _sessionFromDoc(sessionDoc.id, sessionDoc.data());
          if (session == null) continue;
          await tx.insert(
            DatabaseConstants.sessions,
            SessionModel.fromEntity(session).toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });
  }

  Future<void> pushOrganizerEvent({
    required User user,
    required Event event,
  }) async {
    if (!_cloudUserMatches(user)) return;
    if (user.role != 'organizer' && user.role != 'admin') return;
    final firestore = FirebaseFirestore.instance;
    final payload = <String, Object?>{
      'organizerId': event.organizerId,
      'title': event.title,
      'description': event.description,
      'startsAt': Timestamp.fromDate(event.startsAt.toUtc()),
      'endsAt': Timestamp.fromDate(event.endsAt.toUtc()),
      'registrationClosesAt': event.registrationClosesAt == null
          ? null
          : Timestamp.fromDate(event.registrationClosesAt!.toUtc()),
      'location': event.location,
      'latitude': event.latitude,
      'longitude': event.longitude,
      'organizingEntity': event.organizingEntity,
      'purpose': event.purpose,
      'objectives': event.objectives,
      'targetAudience': event.targetAudience,
      'tracks': event.tracks,
      'country': event.country,
      'city': event.city,
      'capacity': event.capacity,
      'eventType': event.eventType,
      'roomCount': event.roomCount,
      'qrEnabled': event.qrEnabled,
      'publicRegistrationEnabled': event.publicRegistrationEnabled,
      'registeredCount': event.registeredCount,
      'isPublished': event.isPublished,
      'status': event.status,
      'createdAt': Timestamp.fromDate(event.createdAt.toUtc()),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    await firestore
        .collection('public_events')
        .doc(event.id)
        .set(payload, SetOptions(merge: true));
    await CloudOutboxService(database).enqueue(
      entityType: 'public_event',
      entityId: event.id,
      operation: 'update',
      payload: payload,
    );
  }

  Future<void> pushOrganizerSession({
    required User user,
    required Session session,
  }) async {
    if (!_cloudUserMatches(user)) return;
    if (user.role != 'organizer' && user.role != 'admin') return;
    final payload = <String, Object?>{
      'eventId': session.eventId,
      'roomId': session.roomId,
      'speakerId': session.speakerId,
      'title': session.title,
      'description': session.description,
      'startsAt': Timestamp.fromDate(session.startsAt.toUtc()),
      'endsAt': Timestamp.fromDate(session.endsAt.toUtc()),
      'maxAttendees': session.maxAttendees,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    await FirebaseFirestore.instance
        .collection('public_sessions')
        .doc(session.id)
        .set(payload, SetOptions(merge: true));
    await CloudOutboxService(database).enqueue(
      entityType: 'public_session',
      entityId: session.id,
      operation: 'update',
      payload: payload,
    );
  }

  Future<void> deleteOrganizerEvent({
    required User user,
    required String eventId,
  }) async {
    if (!_cloudUserMatches(user)) return;
    if (user.role != 'organizer' && user.role != 'admin') return;
    await FirebaseFirestore.instance
        .collection('public_events')
        .doc(eventId)
        .delete();
    await CloudOutboxService(database).enqueue(
      entityType: 'public_event',
      entityId: eventId,
      operation: 'delete',
      payload: const {'uid': ''},
    );
  }

  Future<void> deleteOrganizerSession({
    required User user,
    required String sessionId,
  }) async {
    if (!_cloudUserMatches(user)) return;
    if (user.role != 'organizer' && user.role != 'admin') return;
    await FirebaseFirestore.instance
        .collection('public_sessions')
        .doc(sessionId)
        .delete();
    await CloudOutboxService(database).enqueue(
      entityType: 'public_session',
      entityId: sessionId,
      operation: 'delete',
      payload: const {'uid': ''},
    );
  }

  Event? _eventFromDoc(String id, Map<String, dynamic> data) {
    final startsAt = data['startsAt'];
    final endsAt = data['endsAt'];
    if (startsAt is! Timestamp || endsAt is! Timestamp) return null;
    final registrationClosesAt = data['registrationClosesAt'];
    return Event(
      id: id,
      organizerId: data['organizerId'] as String? ?? '',
      title: data['title'] as String? ?? '',
      description: data['description'] as String? ?? '',
      startsAt: startsAt.toDate().toUtc(),
      endsAt: endsAt.toDate().toUtc(),
      registrationClosesAt: registrationClosesAt is Timestamp
          ? registrationClosesAt.toDate().toUtc()
          : null,
      location: data['location'] as String? ?? '',
      latitude: (data['latitude'] as num?)?.toDouble(),
      longitude: (data['longitude'] as num?)?.toDouble(),
      organizingEntity: data['organizingEntity'] as String? ?? '',
      purpose: data['purpose'] as String? ?? '',
      objectives: (data['objectives'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(),
      targetAudience: data['targetAudience'] as String? ?? '',
      tracks: (data['tracks'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(),
      country: data['country'] as String? ?? '',
      city: data['city'] as String? ?? '',
      capacity: (data['capacity'] as num?)?.toInt() ?? 1,
      eventType: data['eventType'] as String? ?? Event.defaultEventType,
      roomCount: (data['roomCount'] as num?)?.toInt() ?? Event.defaultRoomCount,
      qrEnabled: data['qrEnabled'] as bool? ?? true,
      publicRegistrationEnabled:
          data['publicRegistrationEnabled'] as bool? ?? true,
      registeredCount: (data['registeredCount'] as num?)?.toInt() ?? 0,
      isPublished: data['isPublished'] as bool? ?? false,
      status: data['status'] as String? ?? 'draft',
      createdAt: data['createdAt'] is Timestamp
          ? (data['createdAt'] as Timestamp).toDate().toUtc()
          : DateTime.now().toUtc(),
    );
  }

  Session? _sessionFromDoc(String id, Map<String, dynamic> data) {
    final startsAt = data['startsAt'];
    final endsAt = data['endsAt'];
    if (startsAt is! Timestamp || endsAt is! Timestamp) return null;
    return Session(
      id: id,
      eventId: data['eventId'] as String? ?? '',
      roomId: data['roomId'] as String?,
      speakerId: data['speakerId'] as String?,
      title: data['title'] as String? ?? '',
      description: data['description'] as String? ?? '',
      startsAt: startsAt.toDate().toUtc(),
      endsAt: endsAt.toDate().toUtc(),
      maxAttendees: (data['maxAttendees'] as num?)?.toInt(),
    );
  }
}
