import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../database/database_constants.dart';
import '../database/local_database.dart';
import 'remote_sync_record.dart';

/// Applies owner-scoped remote records without creating local outbox entries.
///
/// The service deliberately uses only [LocalDatabase] and the existing
/// `sync_metadata` table. It does not know about, or call, the sync queue.
final class SyncApplyService {
  const SyncApplyService(this.database);

  final LocalDatabase database;

  static const _statePrefix = 'entity-state:';
  static const _backupPrefix = 'conflict:';
  static const _quarantinePrefix = 'quarantine:';

  static const _ownerFields = <String>{
    'owner_uid',
    'owner_id',
    'user_id',
    'organizer_id',
  };

  static const _entityRank = <String, int>{
    'user': 0,
    'event': 1,
    'room': 2,
    'speaker': 2,
    'session': 3,
    'registration': 4,
    'ticket': 5,
    'attendance': 6,
    'saved_session': 7,
    'rating': 7,
    'contact': 7,
  };

  static const _tableForEntity = <String, String>{
    'user': DatabaseConstants.users,
    'event': DatabaseConstants.events,
    'room': DatabaseConstants.rooms,
    'speaker': DatabaseConstants.speakers,
    'session': DatabaseConstants.sessions,
    'registration': DatabaseConstants.registrations,
    'ticket': DatabaseConstants.tickets,
    'attendance': DatabaseConstants.attendance,
    'saved_session': DatabaseConstants.savedSessions,
    'rating': DatabaseConstants.sessionRatings,
    'contact': DatabaseConstants.businessContacts,
  };

  static const _columnsForEntity = <String, Set<String>>{
    'user': {'id', 'name', 'email', 'phone', 'role', 'created_at'},
    'event': {
      'id',
      'organizer_id',
      'title',
      'description',
      'starts_at',
      'ends_at',
      'registration_closes_at',
      'location',
      'latitude',
      'longitude',
      'organizing_entity',
      'purpose',
      'objectives_json',
      'target_audience',
      'tracks_json',
      'country',
      'city',
      'capacity',
      'event_type',
      'room_count',
      'qr_enabled',
      'public_registration_enabled',
      'registered_count',
      'is_published',
      'status',
      'created_at',
    },
    'room': {'id', 'event_id', 'name', 'capacity'},
    'speaker': {'id', 'event_id', 'name', 'bio'},
    'session': {
      'id',
      'event_id',
      'room_id',
      'speaker_id',
      'title',
      'description',
      'starts_at',
      'ends_at',
      'max_attendees',
    },
    'registration': {'id', 'event_id', 'user_id', 'created_at'},
    'ticket': {'id', 'registration_id', 'qr_nonce', 'issued_at', 'status'},
    'attendance': {'id', 'ticket_id', 'session_id', 'checked_in_at'},
    'saved_session': {'id', 'user_id', 'session_id', 'saved_at'},
    'rating': {'id', 'user_id', 'session_id', 'stars', 'rated_at'},
    'contact': {
      'id',
      'owner_id',
      'name',
      'company',
      'email',
      'phone',
      'source',
      'consented_at',
      'created_at',
      'updated_at',
    },
  };

  static const _publicEventSnapshotFields = <String>{
    'id',
    'organizer_id',
    'title',
    'description',
    'starts_at',
    'ends_at',
    'registration_closes_at',
    'location',
    'latitude',
    'longitude',
    'organizing_entity',
    'purpose',
    'objectives_json',
    'target_audience',
    'tracks_json',
    'country',
    'city',
    'capacity',
    'event_type',
    'room_count',
    'qr_enabled',
    'public_registration_enabled',
    'registered_count',
    'is_published',
    'status',
    'created_at',
  };

  static const _publicSessionSnapshotFields = <String>{
    'id',
    'event_id',
    'room_id',
    'speaker_id',
    'title',
    'description',
    'starts_at',
    'ends_at',
    'max_attendees',
  };

  static const _publicRoomSnapshotFields = <String>{
    'id',
    'event_id',
    'name',
    'capacity',
  };

  static const _publicSpeakerSnapshotFields = <String>{
    'id',
    'event_id',
    'name',
    'bio',
  };

  /// Applies one remote page atomically for [ownerUid].
  ///
  /// An owner mismatch aborts the whole page before any local row is changed.
  /// Malformed rows and rows whose parents are not present are quarantined so
  /// that the remaining records can still be restored.
  Future<SyncApplyResult> apply({
    required String ownerUid,
    required List<RemoteSyncRecord> records,
  }) async {
    final normalizedOwner = ownerUid.trim();
    if (normalizedOwner.isEmpty) {
      throw ArgumentError.value(ownerUid, 'ownerUid', 'المالك مطلوب.');
    }
    for (final record in records) {
      _validateOwnership(normalizedOwner, record);
    }

    final ordered = records.toList(growable: false)..sort(_compareRecords);
    return database.transaction(
      (transaction) => _applyInTransaction(
        transaction,
        ownerUid: normalizedOwner,
        records: ordered,
      ),
    );
  }

  /// Alias useful to callers that name the operation explicitly.
  Future<SyncApplyResult> applyRecords({
    required String ownerUid,
    required List<RemoteSyncRecord> records,
  }) => apply(ownerUid: ownerUid, records: records);

  Future<SyncApplyResult> _applyInTransaction(
    DatabaseExecutor transaction, {
    required String ownerUid,
    required List<RemoteSyncRecord> records,
  }) async {
    var applied = 0;
    var skipped = 0;
    var quarantined = 0;
    var backups = 0;

    for (final record in records) {
      final outcome = await _applyRecord(
        transaction,
        ownerUid: ownerUid,
        record: record,
      );
      applied += outcome.applied ? 1 : 0;
      skipped += outcome.skipped ? 1 : 0;
      quarantined += outcome.quarantined ? 1 : 0;
      backups += outcome.backup ? 1 : 0;
    }
    return SyncApplyResult(
      applied: applied,
      skipped: skipped,
      quarantined: quarantined,
      backups: backups,
    );
  }

  Future<_ApplyOutcome> _applyRecord(
    DatabaseExecutor db, {
    required String ownerUid,
    required RemoteSyncRecord record,
  }) async {
    final entityType = record.entityType;
    final table = _tableForEntity[entityType];
    final columns = _columnsForEntity[entityType];
    if (table == null || columns == null) {
      await _quarantine(
        db,
        record,
        reason: 'unknown-entity',
        detail: 'entityType=$entityType',
      );
      return const _ApplyOutcome(quarantined: true);
    }
    if (record.entityId.isEmpty || record.payload['id'] != record.entityId) {
      await _quarantine(
        db,
        record,
        reason: 'entity-id-mismatch',
        detail: 'payload.id must equal entityId',
      );
      return const _ApplyOutcome(quarantined: true);
    }
    if (!_payloadOwnershipMatches(ownerUid, record.payload)) {
      // This is intentionally a hard rejection: a record from another owner
      // must not be persisted even as a row or a local state marker.
      throw SyncApplyOwnershipException(
        'حمولة $entityType لا تطابق المالك $ownerUid.',
      );
    }

    final stateKey = _stateKey(entityType, record.entityId);
    final oldState = await _readMetadata(db, stateKey);
    final oldVersion = _versionFromState(oldState);
    final incomingVersion = _Version(record.updatedAt, record.syncId);
    final currentTicket = entityType == 'ticket'
        ? await _findById(db, table, record.entityId)
        : null;
    final remoteTicketStatus = record.payload['status'];
    final localTicketStatus = currentTicket?['status'];
    final ticketStatusAdvances =
        !record.deleted &&
        entityType == 'ticket' &&
        remoteTicketStatus is String &&
        localTicketStatus is String &&
        _ticketStatusRank(remoteTicketStatus) >
            _ticketStatusRank(localTicketStatus);
    final ticketStatusRegresses =
        !record.deleted &&
        entityType == 'ticket' &&
        remoteTicketStatus is String &&
        localTicketStatus is String &&
        _ticketStatusRank(remoteTicketStatus) <
            _ticketStatusRank(localTicketStatus);
    if (oldVersion != null &&
        incomingVersion.compareTo(oldVersion) <= 0 &&
        !ticketStatusAdvances) {
      if (ticketStatusRegresses && currentTicket != null) {
        await _writeBackup(
          db,
          record,
          currentTicket,
          reason: 'ticket-monotonic-conflict',
        );
        await _quarantine(
          db,
          record,
          reason: 'ticket-monotonic-conflict',
          detail:
              '$localTicketStatus takes precedence over $remoteTicketStatus',
        );
        return const _ApplyOutcome(
          skipped: true,
          quarantined: true,
          backup: true,
        );
      }
      return const _ApplyOutcome(skipped: true);
    }

    if (!record.deleted) {
      final snapshotsApplied = await _applyEmbeddedSnapshots(
        db,
        ownerUid: ownerUid,
        record: record,
      );
      if (!snapshotsApplied) {
        await _quarantine(
          db,
          record,
          reason: 'invalid-public-snapshot',
          detail: 'snapshot is not a whitelisted, parent-matching map',
        );
        return const _ApplyOutcome(quarantined: true);
      }
    }

    if (record.deleted) {
      if (entityType == 'attendance') {
        await _quarantine(
          db,
          record,
          reason: 'attendance-append-only-tombstone',
          detail: 'remote attendance tombstones never remove local attendance',
        );
        await _writeState(db, stateKey, record);
        return const _ApplyOutcome(applied: true, quarantined: true);
      }

      if (entityType == 'ticket') {
        await _quarantine(
          db,
          record,
          reason: 'ticket-tombstone-not-allowed',
          detail: 'ticket status and attendance history are preserved',
        );
        await _writeState(db, stateKey, record);
        return const _ApplyOutcome(applied: true, quarantined: true);
      }

      final current = await _findById(db, table, record.entityId);
      var backup = false;
      if (current != null) {
        await _writeBackup(
          db,
          record,
          current,
          reason: 'replaced-by-tombstone',
        );
        backup = true;
      }

      // A parent delete would cascade attendance. Keep the row and record a
      // conflict instead whenever an append-only attendance child exists.
      if (await _hasAttendanceDescendant(db, entityType, record.entityId)) {
        await _quarantine(
          db,
          record,
          reason: 'tombstone-preserved-append-only-child',
          detail: 'deleting this parent would remove attendance',
        );
        await _writeState(db, stateKey, record);
        return _ApplyOutcome(applied: true, quarantined: true, backup: backup);
      }
      await db.delete(table, where: 'id = ?', whereArgs: [record.entityId]);
      await _writeState(db, stateKey, record);
      return _ApplyOutcome(applied: true, backup: backup);
    }

    final values = <String, Object?>{};
    for (final entry in record.payload.entries) {
      if (columns.contains(entry.key)) values[entry.key] = entry.value;
    }
    values['id'] = record.entityId;
    if (entityType == 'event' && !_validEventMetadata(values)) {
      await _quarantine(
        db,
        record,
        reason: 'invalid-event-metadata',
        detail: 'event metadata or GPS coordinates are invalid',
      );
      return const _ApplyOutcome(quarantined: true);
    }
    if (!await _parentsExist(db, entityType, values)) {
      await _quarantine(
        db,
        record,
        reason: 'missing-foreign-key-parent',
        detail: _missingParentDetail(entityType, values),
      );
      return const _ApplyOutcome(quarantined: true);
    }

    final current = await _findById(db, table, record.entityId);
    if (entityType == 'attendance') {
      return _applyAttendance(
        db,
        record: record,
        values: values,
        current: current,
        stateKey: stateKey,
      );
    }

    if (current == null) {
      try {
        await db.insert(table, values);
      } on Object catch (error) {
        await _quarantine(
          db,
          record,
          reason: 'row-rejected',
          detail: error.toString(),
        );
        return const _ApplyOutcome(quarantined: true);
      }
      await _writeState(db, stateKey, record);
      return const _ApplyOutcome(applied: true);
    }

    if (_sameRow(current, values)) {
      await _writeState(db, stateKey, record);
      return const _ApplyOutcome(applied: true);
    }

    if (entityType == 'ticket') {
      final result = await _applyTicket(
        db,
        record: record,
        values: values,
        current: current,
        stateKey: stateKey,
        versionFloor: oldVersion,
      );
      return result;
    }

    await _writeBackup(db, record, current, reason: 'lww-replaced');
    try {
      await db.update(
        table,
        values,
        where: 'id = ?',
        whereArgs: [record.entityId],
      );
    } on Object catch (error) {
      await _quarantine(
        db,
        record,
        reason: 'row-rejected',
        detail: error.toString(),
      );
      return const _ApplyOutcome(quarantined: true, backup: true);
    }
    await _writeState(db, stateKey, record);
    return const _ApplyOutcome(applied: true, backup: true);
  }

  Future<_ApplyOutcome> _applyAttendance(
    DatabaseExecutor db, {
    required RemoteSyncRecord record,
    required Map<String, Object?> values,
    required Map<String, Object?>? current,
    required String stateKey,
  }) async {
    final samePair = await db.query(
      DatabaseConstants.attendance,
      columns: const ['id', 'ticket_id', 'session_id', 'checked_in_at'],
      where: 'ticket_id = ? AND session_id = ?',
      whereArgs: [values['ticket_id'], values['session_id']],
      limit: 1,
    );
    final existing = current ?? (samePair.isEmpty ? null : samePair.first);
    if (existing != null) {
      await _writeState(db, stateKey, record);
      if (!_sameRow(existing, values)) {
        await _quarantine(
          db,
          record,
          reason: 'attendance-append-only-conflict',
          detail: 'existing attendance is immutable',
        );
        return const _ApplyOutcome(applied: true, quarantined: true);
      }
      return const _ApplyOutcome(applied: true);
    }
    try {
      await db.insert(DatabaseConstants.attendance, values);
    } on Object catch (error) {
      await _quarantine(
        db,
        record,
        reason: 'attendance-row-rejected',
        detail: error.toString(),
      );
      return const _ApplyOutcome(quarantined: true);
    }
    await _writeState(db, stateKey, record);
    return const _ApplyOutcome(applied: true);
  }

  Future<_ApplyOutcome> _applyTicket(
    DatabaseExecutor db, {
    required RemoteSyncRecord record,
    required Map<String, Object?> values,
    required Map<String, Object?> current,
    required String stateKey,
    required _Version? versionFloor,
  }) async {
    final localStatus = current['status'] as String?;
    final remoteStatus = values['status'] as String?;
    if (localStatus != null &&
        remoteStatus != null &&
        _ticketStatusRank(localStatus) > _ticketStatusRank(remoteStatus)) {
      await _writeBackup(
        db,
        record,
        current,
        reason: 'ticket-monotonic-conflict',
      );
      await _quarantine(
        db,
        record,
        reason: 'ticket-monotonic-conflict',
        detail: '$localStatus takes precedence over $remoteStatus',
      );
      await _writeState(db, stateKey, record);
      return const _ApplyOutcome(
        applied: true,
        quarantined: true,
        backup: true,
      );
    }
    await _writeBackup(db, record, current, reason: 'lww-replaced');
    try {
      await db.update(
        DatabaseConstants.tickets,
        values,
        where: 'id = ?',
        whereArgs: [record.entityId],
      );
    } on Object catch (error) {
      await _quarantine(
        db,
        record,
        reason: 'ticket-row-rejected',
        detail: error.toString(),
      );
      return const _ApplyOutcome(quarantined: true, backup: true);
    }
    await _writeState(db, stateKey, record, versionFloor: versionFloor);
    return const _ApplyOutcome(applied: true, backup: true);
  }

  /// Applies the optional public graph embedded in a private record. No
  /// organizer profile is restored; an organizer FK is backed by a stub.
  Future<bool> _applyEmbeddedSnapshots(
    DatabaseExecutor db, {
    required String ownerUid,
    required RemoteSyncRecord record,
  }) async {
    final payload = record.payload;
    final rawSession = payload['public_session_snapshot'];
    final sessionMap = rawSession is Map
        ? Map<String, Object?>.from(rawSession)
        : null;
    var expectedEventId = await _expectedEventId(db, record);
    if (expectedEventId == null) {
      final fromSession = sessionMap?['event_id'];
      if (fromSession is String && fromSession.isNotEmpty) {
        expectedEventId = fromSession;
      }
    }

    final rawEvent = payload['public_event_snapshot'];
    if (rawEvent != null) {
      if (expectedEventId == null || rawEvent is! Map) return false;
      final snapshot = Map<String, Object?>.from(rawEvent);
      if (!_hasOnly(snapshot, _publicEventSnapshotFields) ||
          snapshot['id'] != expectedEventId) {
        return false;
      }
      if (!await _applyPublicEventSnapshot(
        db,
        ownerUid: ownerUid,
        snapshot: snapshot,
        source: record,
      )) {
        return false;
      }
    }

    if (sessionMap != null) {
      if (!_hasOnly(sessionMap, _publicSessionSnapshotFields) ||
          sessionMap['id'] != _expectedSessionId(record) ||
          sessionMap['event_id'] != expectedEventId) {
        return false;
      }
      final room = sessionMap['room_id'];
      final speaker = sessionMap['speaker_id'];
      final rawRoom = payload['public_room_snapshot'];
      final rawSpeaker = payload['public_speaker_snapshot'];
      if (room != null) {
        if (room is! String || rawRoom is! Map) return false;
        final snapshot = Map<String, Object?>.from(rawRoom);
        if (!_hasOnly(snapshot, _publicRoomSnapshotFields) ||
            snapshot['id'] != room ||
            snapshot['event_id'] != expectedEventId ||
            !await _applyPublicRoomSnapshot(
              db,
              snapshot: snapshot,
              source: record,
            )) {
          return false;
        }
      } else if (rawRoom != null) {
        return false;
      }
      if (speaker != null) {
        if (speaker is! String || rawSpeaker is! Map) return false;
        final snapshot = Map<String, Object?>.from(rawSpeaker);
        if (!_hasOnly(snapshot, _publicSpeakerSnapshotFields) ||
            snapshot['id'] != speaker ||
            snapshot['event_id'] != expectedEventId ||
            !await _applyPublicSpeakerSnapshot(
              db,
              snapshot: snapshot,
              source: record,
            )) {
          return false;
        }
      } else if (rawSpeaker != null) {
        return false;
      }
      if (!await _applyPublicSessionSnapshot(
        db,
        snapshot: sessionMap,
        source: record,
      )) {
        return false;
      }
    } else if (rawSession != null) {
      return false;
    }
    if (payload['public_room_snapshot'] != null && sessionMap == null) {
      return false;
    }
    if (payload['public_speaker_snapshot'] != null && sessionMap == null) {
      return false;
    }
    if (record.entityType == 'attendance' &&
        payload['restore_attendee_snapshot'] != null) {
      if (!await _applyRestoreAttendeeSnapshot(
        db,
        ownerUid: ownerUid,
        record: record,
        eventId: expectedEventId,
      )) {
        return false;
      }
    }
    return true;
  }

  static bool _hasOnly(Map<String, Object?> value, Set<String> whitelist) =>
      value.keys.every(whitelist.contains);

  Future<String?> _expectedEventId(
    DatabaseExecutor db,
    RemoteSyncRecord record,
  ) async {
    final direct = record.payload['event_id'];
    if (direct is String && direct.isNotEmpty) return direct;
    if (record.entityType == 'ticket') {
      final registrationId = record.payload['registration_id'];
      if (registrationId is! String) return null;
      final rows = await db.query(
        DatabaseConstants.registrations,
        columns: const ['event_id'],
        where: 'id = ?',
        whereArgs: [registrationId],
        limit: 1,
      );
      return rows.isEmpty ? null : rows.first['event_id'] as String?;
    }
    if (record.entityType == 'saved_session' || record.entityType == 'rating') {
      final sessionId = record.payload['session_id'];
      if (sessionId is! String) return null;
      final rows = await db.query(
        DatabaseConstants.sessions,
        columns: const ['event_id'],
        where: 'id = ?',
        whereArgs: [sessionId],
        limit: 1,
      );
      return rows.isEmpty ? null : rows.first['event_id'] as String?;
    }
    return null;
  }

  Future<bool> _applyRestoreAttendeeSnapshot(
    DatabaseExecutor db, {
    required String ownerUid,
    required RemoteSyncRecord record,
    required String? eventId,
  }) async {
    final raw = record.payload['restore_attendee_snapshot'];
    if (raw is! Map) return false;
    final snapshot = Map<String, Object?>.from(raw);
    const allowedTopLevel = <String>{
      'user',
      'participant',
      'registration',
      'ticket',
      'user_id',
      'registration_id',
      'ticket_id',
      'event_id',
      'name',
      'qr_nonce',
      'status',
      'created_at',
      'issued_at',
    };
    if (!_hasOnly(snapshot, allowedTopLevel) ||
        snapshot.keys.any(
          (key) => key.contains('uid') || key == 'email' || key == 'phone',
        )) {
      return false;
    }

    Map<String, Object?>? nested(String first, String second) {
      final value = snapshot[first] ?? snapshot[second];
      if (value == null) return null;
      return value is Map ? Map<String, Object?>.from(value) : null;
    }

    final user = nested('user', 'participant');
    final registration = snapshot['registration'] is Map
        ? Map<String, Object?>.from(snapshot['registration']! as Map)
        : null;
    final ticket = snapshot['ticket'] is Map
        ? Map<String, Object?>.from(snapshot['ticket']! as Map)
        : null;
    const userFields = {'id', 'name'};
    const registrationFields = {'id', 'event_id', 'user_id', 'created_at'};
    const ticketFields = {
      'id',
      'registration_id',
      'qr_nonce',
      'status',
      'issued_at',
    };
    if (user != null && !_hasOnly(user, userFields)) return false;
    if (registration != null && !_hasOnly(registration, registrationFields))
      return false;
    if (ticket != null && !_hasOnly(ticket, ticketFields)) return false;

    final userId = _redactedId(user?['id'] ?? snapshot['user_id']);
    final registrationId = _redactedId(
      registration?['id'] ?? snapshot['registration_id'],
    );
    final ticketId = _redactedId(ticket?['id'] ?? snapshot['ticket_id']);
    final attendanceTicketId = record.payload['ticket_id'];
    if (userId == null ||
        registrationId == null ||
        ticketId == null ||
        attendanceTicketId != ticketId ||
        (eventId == null || eventId.isEmpty) ||
        (snapshot['event_id'] != null && snapshot['event_id'] != eventId)) {
      return false;
    }
    final name = user?['name'] ?? snapshot['name'];
    if (name != null && name != 'مشارك مستعاد') return false;
    final qrNonce = ticket?['qr_nonce'] ?? snapshot['qr_nonce'];
    final status = ticket?['status'] ?? snapshot['status'];
    if (qrNonce is! String ||
        !qrNonce.startsWith('redacted:') ||
        status != 'used') {
      return false;
    }
    final registrationEvent = registration?['event_id'];
    final registrationUser = registration?['user_id'];
    if (registrationEvent != null && registrationEvent != eventId) return false;
    if (registrationUser != null && registrationUser != userId) return false;
    final ticketRegistration = ticket?['registration_id'];
    if (ticketRegistration != null && ticketRegistration != registrationId)
      return false;

    if (await _findById(db, DatabaseConstants.users, userId) == null) {
      try {
        await db.insert(DatabaseConstants.users, {
          'id': userId,
          'name': 'مشارك مستعاد',
          'email': 'stub-attendee-${_safeLocalId(userId)}@local.invalid',
          'phone': '',
          'role': 'participant',
          'created_at': record.createdAt.toUtc().toIso8601String(),
        });
      } on Object {
        return false;
      }
    }
    if (await _findById(db, DatabaseConstants.registrations, registrationId) ==
        null) {
      try {
        await db.insert(DatabaseConstants.registrations, {
          'id': registrationId,
          'event_id': eventId,
          'user_id': userId,
          'created_at':
              registration?['created_at'] ??
              record.createdAt.toUtc().toIso8601String(),
        });
      } on Object {
        return false;
      }
    }
    if (await _findById(db, DatabaseConstants.tickets, ticketId) == null) {
      try {
        await db.insert(DatabaseConstants.tickets, {
          'id': ticketId,
          'registration_id': registrationId,
          'qr_nonce': qrNonce,
          'issued_at':
              ticket?['issued_at'] ??
              record.createdAt.toUtc().toIso8601String(),
          'status': 'used',
        });
      } on Object {
        return false;
      }
    }
    return true;
  }

  static bool _validEventMetadata(Map<String, Object?> values) {
    for (final entry in const <String, int>{
      'organizing_entity': 200,
      'purpose': 2000,
      'target_audience': 300,
      'country': 100,
      'city': 100,
    }.entries) {
      final value = values[entry.key];
      if (value != null &&
          (value is! String || value.trim().length > entry.value)) {
        return false;
      }
    }
    if (!_validJsonTextList(values['objectives_json'], 10, 500) ||
        !_validJsonTextList(values['tracks_json'], 20, 120)) {
      return false;
    }

    final latitude = values['latitude'];
    final longitude = values['longitude'];
    if ((latitude == null) != (longitude == null)) return false;
    if (latitude == null) return true;
    return latitude is num &&
        longitude is num &&
        latitude >= -90 &&
        latitude <= 90 &&
        longitude >= -180 &&
        longitude <= 180;
  }

  static bool _validJsonTextList(Object? raw, int maxItems, int maxLength) {
    if (raw == null) return true;
    if (raw is! String) return false;
    try {
      final decoded = jsonDecode(raw);
      return decoded is List &&
          decoded.length <= maxItems &&
          decoded.every(
            (item) =>
                item is String &&
                item.trim().isNotEmpty &&
                item.trim().length <= maxLength,
          );
    } on FormatException {
      return false;
    }
  }

  static String? _redactedId(Object? value) {
    if (value is! String || value.length < 3 || value.length > 256) return null;
    if (value.contains('@') ||
        value.contains('/') ||
        value.contains('\\') ||
        value.contains(' ') ||
        value.contains('\n'))
      return null;
    return value;
  }

  String? _expectedSessionId(RemoteSyncRecord record) {
    if (record.entityType == 'session') return record.entityId;
    final value = record.payload['session_id'];
    return value is String && value.isNotEmpty ? value : null;
  }

  Future<bool> _applyPublicEventSnapshot(
    DatabaseExecutor db, {
    required String ownerUid,
    required Map<String, Object?> snapshot,
    required RemoteSyncRecord source,
  }) async {
    final id = snapshot['id'];
    final organizerId = snapshot['organizer_id'];
    if (id is! String ||
        id.isEmpty ||
        organizerId is! String ||
        organizerId.isEmpty) {
      return false;
    }
    if (!await _ensureOrganizerStub(db, organizerId, source)) return false;
    final values = <String, Object?>{
      'id': id,
      'organizer_id': organizerId,
      'title': snapshot['title'] ?? '',
      'description': snapshot['description'] ?? '',
      'starts_at': snapshot['starts_at'],
      'ends_at': snapshot['ends_at'],
      'registration_closes_at': snapshot['registration_closes_at'],
      'location': snapshot['location'] ?? '',
      'latitude': snapshot['latitude'],
      'longitude': snapshot['longitude'],
      'organizing_entity': snapshot['organizing_entity'] ?? '',
      'purpose': snapshot['purpose'] ?? '',
      'objectives_json': snapshot['objectives_json'] ?? '[]',
      'target_audience': snapshot['target_audience'] ?? '',
      'tracks_json': snapshot['tracks_json'] ?? '[]',
      'country': snapshot['country'] ?? '',
      'city': snapshot['city'] ?? '',
      'capacity': snapshot['capacity'] ?? 1,
      'event_type': snapshot['event_type'] ?? 'conference',
      'room_count': snapshot['room_count'] ?? 1,
      'qr_enabled': snapshot['qr_enabled'] ?? 1,
      'public_registration_enabled':
          snapshot['public_registration_enabled'] ?? 1,
      'registered_count': snapshot['registered_count'] ?? 0,
      'is_published': snapshot['is_published'] ?? 0,
      'status': snapshot['status'] ?? 'active',
      'created_at':
          snapshot['created_at'] ?? source.createdAt.toUtc().toIso8601String(),
    };
    if (!_validEventMetadata(values) ||
        values['starts_at'] is! String ||
        values['ends_at'] is! String ||
        values['capacity'] is! num ||
        (values['capacity']! as num).toInt() < 1) {
      return false;
    }
    final key = 'sync_public_event_snapshot:$id';
    if (!await _snapshotVersionIsNew(db, key, source)) return true;
    final current = await _findById(db, DatabaseConstants.events, id);
    if (current == null) {
      try {
        await db.insert(DatabaseConstants.events, values);
      } on Object {
        return false;
      }
    } else if (!_sameRow(current, values)) {
      await _writeBackup(
        db,
        _snapshotRecord(source, 'event', id, values),
        current,
        reason: 'public-event-snapshot-replaced',
      );
      try {
        await db.update(
          DatabaseConstants.events,
          values,
          where: 'id = ?',
          whereArgs: [id],
        );
      } on Object {
        return false;
      }
    }
    await _writeSnapshotState(
      db,
      key,
      source,
      entityType: 'event',
      entityId: id,
      ownerUid: ownerUid,
    );
    return true;
  }

  Future<bool> _applyPublicSessionSnapshot(
    DatabaseExecutor db, {
    required Map<String, Object?> snapshot,
    required RemoteSyncRecord source,
  }) async {
    final id = snapshot['id'];
    final eventId = snapshot['event_id'];
    if (id is! String || id.isEmpty || eventId is! String || eventId.isEmpty)
      return false;
    if (await _findById(db, DatabaseConstants.events, eventId) == null)
      return false;
    final values = <String, Object?>{
      'id': id,
      'event_id': eventId,
      'room_id': snapshot['room_id'],
      'speaker_id': snapshot['speaker_id'],
      'title': snapshot['title'] ?? '',
      'description': snapshot['description'] ?? '',
      'starts_at': snapshot['starts_at'],
      'ends_at': snapshot['ends_at'],
      'max_attendees': snapshot['max_attendees'],
    };
    if (values['starts_at'] is! String || values['ends_at'] is! String)
      return false;
    final key = 'sync_public_session_snapshot:$id';
    if (!await _snapshotVersionIsNew(db, key, source)) return true;
    final current = await _findById(db, DatabaseConstants.sessions, id);
    if (current == null) {
      try {
        await db.insert(DatabaseConstants.sessions, values);
      } on Object {
        return false;
      }
    } else if (!_sameRow(current, values)) {
      await _writeBackup(
        db,
        _snapshotRecord(source, 'session', id, values),
        current,
        reason: 'public-session-snapshot-replaced',
      );
      try {
        await db.update(
          DatabaseConstants.sessions,
          values,
          where: 'id = ?',
          whereArgs: [id],
        );
      } on Object {
        return false;
      }
    }
    await _writeSnapshotState(
      db,
      key,
      source,
      entityType: 'session',
      entityId: id,
    );
    return true;
  }

  Future<bool> _applyPublicRoomSnapshot(
    DatabaseExecutor db, {
    required Map<String, Object?> snapshot,
    required RemoteSyncRecord source,
  }) async => _applyPublicChildSnapshot(
    db,
    entityType: 'room',
    table: DatabaseConstants.rooms,
    snapshot: snapshot,
    source: source,
    requiredFields: {'id', 'event_id', 'name', 'capacity'},
  );

  Future<bool> _applyPublicSpeakerSnapshot(
    DatabaseExecutor db, {
    required Map<String, Object?> snapshot,
    required RemoteSyncRecord source,
  }) async => _applyPublicChildSnapshot(
    db,
    entityType: 'speaker',
    table: DatabaseConstants.speakers,
    snapshot: snapshot,
    source: source,
    requiredFields: {'id', 'event_id', 'name', 'bio'},
  );

  Future<bool> _applyPublicChildSnapshot(
    DatabaseExecutor db, {
    required String entityType,
    required String table,
    required Map<String, Object?> snapshot,
    required RemoteSyncRecord source,
    required Set<String> requiredFields,
  }) async {
    final id = snapshot['id'];
    final eventId = snapshot['event_id'];
    if (id is! String ||
        id.isEmpty ||
        eventId is! String ||
        eventId.isEmpty ||
        !requiredFields.every(snapshot.containsKey) ||
        await _findById(db, DatabaseConstants.events, eventId) == null)
      return false;
    final key = 'sync_public_${entityType}_snapshot:$id';
    if (!await _snapshotVersionIsNew(db, key, source)) return true;
    final current = await _findById(db, table, id);
    final values = Map<String, Object?>.from(snapshot);
    if (current == null) {
      try {
        await db.insert(table, values);
      } on Object {
        return false;
      }
    } else if (!_sameRow(current, values)) {
      await _writeBackup(
        db,
        _snapshotRecord(source, entityType, id, values),
        current,
        reason: 'public-$entityType-snapshot-replaced',
      );
      try {
        await db.update(table, values, where: 'id = ?', whereArgs: [id]);
      } on Object {
        return false;
      }
    }
    await _writeSnapshotState(
      db,
      key,
      source,
      entityType: entityType,
      entityId: id,
    );
    return true;
  }

  Future<bool> _snapshotVersionIsNew(
    DatabaseExecutor db,
    String key,
    RemoteSyncRecord source,
  ) async {
    final oldVersion = _versionFromState(await _readMetadata(db, key));
    return oldVersion == null ||
        _Version(source.updatedAt, source.syncId).compareTo(oldVersion) > 0;
  }

  Future<void> _writeSnapshotState(
    DatabaseExecutor db,
    String key,
    RemoteSyncRecord source, {
    required String entityType,
    required String entityId,
    String? ownerUid,
  }) => _writeMetadata(db, key, {
    'entityType': entityType,
    'entityId': entityId,
    'updatedAt': source.updatedAt.toUtc().toIso8601String(),
    'syncId': source.syncId,
    'deleted': false,
    'public': true,
    if (ownerUid != null) 'ownerUid': ownerUid,
  });

  Future<bool> _ensureOrganizerStub(
    DatabaseExecutor db,
    String organizerId,
    RemoteSyncRecord source,
  ) async {
    if (await _findById(db, DatabaseConstants.users, organizerId) != null)
      return true;
    try {
      await db.insert(DatabaseConstants.users, {
        'id': organizerId,
        'name': '',
        'email': 'stub-${_safeLocalId(organizerId)}@local.invalid',
        'phone': '',
        'role': 'organizer',
        'created_at': source.createdAt.toUtc().toIso8601String(),
      });
      return true;
    } on Object {
      return false;
    }
  }

  static String _safeLocalId(String value) =>
      value.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  static RemoteSyncRecord _snapshotRecord(
    RemoteSyncRecord source,
    String entityType,
    String entityId,
    Map<String, Object?> payload,
  ) => RemoteSyncRecord(
    documentId: source.documentId,
    ownerUid: source.ownerUid,
    entityType: entityType,
    entityId: entityId,
    payload: payload,
    deleted: false,
    updatedAt: source.updatedAt,
    createdAt: source.createdAt,
    syncId: 'public:${source.syncId}:$entityType:$entityId',
  );

  Future<bool> _parentsExist(
    DatabaseExecutor db,
    String entityType,
    Map<String, Object?> values,
  ) async {
    Future<bool> exists(String table, Object? id) async {
      if (id is! String || id.isEmpty) return false;
      return (await db.query(
        table,
        columns: const ['id'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      )).isNotEmpty;
    }

    Future<bool> belongsToEvent(
      String table,
      Object? id,
      Object? eventId,
    ) async {
      if (id is! String ||
          id.isEmpty ||
          eventId is! String ||
          eventId.isEmpty) {
        return false;
      }
      return (await db.query(
        table,
        columns: const ['id'],
        where: 'id = ? AND event_id = ?',
        whereArgs: [id, eventId],
        limit: 1,
      )).isNotEmpty;
    }

    switch (entityType) {
      case 'event':
        return exists(DatabaseConstants.users, values['organizer_id']);
      case 'room':
      case 'speaker':
        return exists(DatabaseConstants.events, values['event_id']);
      case 'session':
        if (!await exists(DatabaseConstants.events, values['event_id']))
          return false;
        if (values['room_id'] != null &&
            !await belongsToEvent(
              DatabaseConstants.rooms,
              values['room_id'],
              values['event_id'],
            ))
          return false;
        if (values['speaker_id'] != null &&
            !await belongsToEvent(
              DatabaseConstants.speakers,
              values['speaker_id'],
              values['event_id'],
            ))
          return false;
        return true;
      case 'registration':
        return await exists(DatabaseConstants.events, values['event_id']) &&
            await exists(DatabaseConstants.users, values['user_id']);
      case 'ticket':
        return exists(
          DatabaseConstants.registrations,
          values['registration_id'],
        );
      case 'attendance':
        return await exists(DatabaseConstants.tickets, values['ticket_id']) &&
            await exists(DatabaseConstants.sessions, values['session_id']);
      case 'saved_session':
      case 'rating':
        return await exists(DatabaseConstants.users, values['user_id']) &&
            await exists(DatabaseConstants.sessions, values['session_id']);
      case 'contact':
        return exists(DatabaseConstants.users, values['owner_id']);
      case 'user':
        return true;
      default:
        return false;
    }
  }

  String _missingParentDetail(String entityType, Map<String, Object?> values) {
    switch (entityType) {
      case 'event':
        return 'users:${values['organizer_id']}';
      case 'room':
      case 'speaker':
        return 'events:${values['event_id']}';
      case 'session':
        return 'event/room/speaker parent missing';
      case 'registration':
        return 'event:${values['event_id']} or user:${values['user_id']}';
      case 'ticket':
        return 'registrations:${values['registration_id']}';
      case 'attendance':
        return 'ticket:${values['ticket_id']} or session:${values['session_id']}';
      case 'saved_session':
      case 'rating':
        return 'user:${values['user_id']} or session:${values['session_id']}';
      case 'contact':
        return 'users:${values['owner_id']}';
      default:
        return 'parent missing';
    }
  }

  Future<bool> _hasAttendanceDescendant(
    DatabaseExecutor db,
    String entityType,
    String entityId,
  ) async {
    String? where;
    List<Object?>? args;
    switch (entityType) {
      case 'ticket':
        where = 'ticket_id = ?';
        args = [entityId];
      case 'session':
        where = 'session_id = ?';
        args = [entityId];
      case 'event':
        final rows = await db.query(
          DatabaseConstants.attendance,
          columns: const ['id'],
          where: 'ticket_id IN (SELECT id FROM tickets WHERE registration_id IN (SELECT id FROM registrations WHERE event_id = ?)) OR session_id IN (SELECT id FROM sessions WHERE event_id = ?)',
          whereArgs: [entityId, entityId],
          limit: 1,
        );
        return rows.isNotEmpty;
      default:
        return false;
    }
    return (await db.query(
      DatabaseConstants.attendance,
      columns: const ['id'],
      where: where,
      whereArgs: args,
      limit: 1,
    )).isNotEmpty;
  }

  Future<Map<String, Object?>?> _findById(
    DatabaseExecutor db,
    String table,
    String id,
  ) async {
    final rows = await db.query(
      table,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<Map<String, Object?>?> _readMetadata(
    DatabaseExecutor db,
    String key,
  ) async {
    final rows = await db.query(
      DatabaseConstants.syncMetadata,
      columns: const ['key', 'value', 'updated_at'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final raw = rows.first['value'];
    if (raw is! String) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, Object?>.from(decoded) : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> _writeState(
    DatabaseExecutor db,
    String key,
    RemoteSyncRecord record, {
    _Version? versionFloor,
  }) async {
    final incomingVersion = _Version(record.updatedAt, record.syncId);
    final stateVersion =
        versionFloor != null && incomingVersion.compareTo(versionFloor) < 0
        ? versionFloor
        : incomingVersion;
    await _writeMetadata(db, key, {
      'entityType': record.entityType,
      'entityId': record.entityId,
      'updatedAt': stateVersion.updatedAt.toUtc().toIso8601String(),
      'syncId': stateVersion.syncId,
      'updated_at': stateVersion.updatedAt.toUtc().toIso8601String(),
      'sync_id': stateVersion.syncId,
      'operation': record.deleted ? 'delete' : 'update',
      'deleted': record.deleted,
      'payload': record.payload,
    });
  }

  Future<void> _writeBackup(
    DatabaseExecutor db,
    RemoteSyncRecord record,
    Map<String, Object?> local, {
    required String reason,
  }) => _writeMetadata(db, _backupKey(record), {
    'entityType': record.entityType,
    'entityId': record.entityId,
    'reason': reason,
    'remoteUpdatedAt': record.updatedAt.toUtc().toIso8601String(),
    'remoteSyncId': record.syncId,
    'savedAt': DateTime.now().toUtc().toIso8601String(),
    'local': local,
  });

  Future<void> _quarantine(
    DatabaseExecutor db,
    RemoteSyncRecord record, {
    required String reason,
    required String detail,
  }) => _writeMetadata(db, _quarantineKey(record), {
    'entityType': record.entityType,
    'entityId': record.entityId,
    'reason': reason,
    'detail': detail,
    'ownerUid': record.ownerUid,
    'updatedAt': record.updatedAt.toUtc().toIso8601String(),
    'syncId': record.syncId,
    'deleted': record.deleted,
    'payload': record.payload,
    'savedAt': DateTime.now().toUtc().toIso8601String(),
  });

  Future<void> _writeMetadata(
    DatabaseExecutor db,
    String key,
    Map<String, Object?> value,
  ) async {
    await db.insert(DatabaseConstants.syncMetadata, {
      'key': key,
      'value': jsonEncode(value),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  void _validateOwnership(String ownerUid, RemoteSyncRecord record) {
    if (record.ownerUid != ownerUid) {
      throw SyncApplyOwnershipException(
        'سجل ${record.entityType}/${record.entityId} لا يخص $ownerUid.',
      );
    }
    if (!_tableForEntity.containsKey(record.entityType)) {
      return;
    }
    if (!_payloadOwnershipMatches(ownerUid, record.payload)) {
      throw SyncApplyOwnershipException(
        'حمولة ${record.entityType}/${record.entityId} لا تطابق $ownerUid.',
      );
    }
  }

  bool _payloadOwnershipMatches(String ownerUid, Map<String, Object?> payload) {
    for (final field in _ownerFields) {
      if (!payload.containsKey(field)) continue;
      final value = payload[field];
      if (value is! String || value != ownerUid) return false;
    }
    return true;
  }

  static int _compareRecords(RemoteSyncRecord a, RemoteSyncRecord b) {
    final aRank = a.deleted
        ? -(_entityRank[a.entityType] ?? 99)
        : (_entityRank[a.entityType] ?? 99);
    final bRank = b.deleted
        ? -(_entityRank[b.entityType] ?? 99)
        : (_entityRank[b.entityType] ?? 99);
    final rank = aRank.compareTo(bRank);
    if (rank != 0) return rank;
    final type = a.entityType.compareTo(b.entityType);
    if (type != 0) return type;
    final id = a.entityId.compareTo(b.entityId);
    if (id != 0) return id;
    final date = a.updatedAt.compareTo(b.updatedAt);
    if (date != 0) return date;
    return a.syncId.compareTo(b.syncId);
  }

  static String _stateKey(String type, String id) => '$_statePrefix$type:$id';
  static String _backupKey(RemoteSyncRecord record) =>
      '$_backupPrefix${record.entityType}:${record.entityId}:${record.syncId}';
  static String _quarantineKey(RemoteSyncRecord record) =>
      '$_quarantinePrefix${record.entityType}:${record.entityId}:${record.syncId}';

  static _Version? _versionFromState(Map<String, Object?>? state) {
    final rawDate = state?['updatedAt'] ?? state?['updated_at'];
    final syncId = state?['syncId'] ?? state?['sync_id'];
    if (rawDate is! String || syncId is! String) return null;
    try {
      return _Version(DateTime.parse(rawDate).toUtc(), syncId);
    } on FormatException {
      return null;
    }
  }

  static bool _sameRow(
    Map<String, Object?> current,
    Map<String, Object?> incoming,
  ) {
    for (final key in incoming.keys) {
      if (current[key] != incoming[key]) return false;
    }
    return true;
  }

  static int _ticketStatusRank(String status) => switch (status) {
    'issued' => 0,
    'expired' => 1,
    'cancelled' => 2,
    'used' => 3,
    _ => -1,
  };
}

final class SyncApplyResult {
  const SyncApplyResult({
    required this.applied,
    required this.skipped,
    required this.quarantined,
    required this.backups,
  });

  final int applied;
  final int skipped;
  final int quarantined;
  final int backups;
}

final class SyncApplyOwnershipException implements Exception {
  const SyncApplyOwnershipException(this.message);

  final String message;

  @override
  String toString() => message;
}

final class _Version {
  const _Version(this.updatedAt, this.syncId);

  final DateTime updatedAt;
  final String syncId;

  int compareTo(_Version other) {
    final date = updatedAt.compareTo(other.updatedAt);
    return date == 0 ? syncId.compareTo(other.syncId) : date;
  }
}

final class _ApplyOutcome {
  const _ApplyOutcome({
    this.applied = false,
    this.skipped = false,
    this.quarantined = false,
    this.backup = false,
  });

  final bool applied;
  final bool skipped;
  final bool quarantined;
  final bool backup;
}
