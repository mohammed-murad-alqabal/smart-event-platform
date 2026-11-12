'use strict';

const crypto = require('node:crypto');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { onDocumentDeleted } = require('firebase-functions/v2/firestore');
const { onSchedule } = require('firebase-functions/v2/scheduler');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldPath, FieldValue, Timestamp } = require('firebase-admin/firestore');
const { getStorage } = require('firebase-admin/storage');
const {
  cleanupExpiredSessionAttachments,
  cleanupSessionAttachmentsForEvent,
} = require('./session_attachment_cleanup');

initializeApp();
const db = getFirestore();

const PUBLIC_EVENTS = 'public_events';
const EVENT_CONTROL = 'public_event_control';
const PARTICIPANT_REGISTRATIONS = 'public_event_registrations';
const REGISTRATION_IDEMPOTENCY = 'registration_idempotency';
const EVENT_TYPES = new Set(['conference', 'workshop', 'exhibition', 'meetup', 'training']);
const EVENT_FIELDS = new Set([
  'id', 'title', 'description', 'startsAt', 'endsAt', 'registrationClosesAt',
  'location', 'latitude', 'longitude', 'organizingEntity', 'purpose', 'objectives', 'targetAudience',
  'tracks', 'country', 'city', 'capacity', 'eventType', 'roomCount', 'qrEnabled',
  'publicRegistrationEnabled', 'status', 'createdAt',
]);

function requireAuth(request) {
  if (!request.auth || !request.auth.uid) {
    throw new HttpsError('unauthenticated', 'Authentication is required.');
  }
  return request.auth.uid;
}

function requireMap(data, field = 'data') {
  if (!data || typeof data !== 'object' || Array.isArray(data)) {
    throw new HttpsError('invalid-argument', `${field} must be an object.`);
  }
  return data;
}

function requireString(value, field, { maxLength = 256, allowEmpty = false } = {}) {
  if (typeof value !== 'string') {
    throw new HttpsError('invalid-argument', `${field} must be a string.`);
  }
  const normalized = value.trim();
  if ((!allowEmpty && normalized.length === 0) || normalized.length > maxLength) {
    throw new HttpsError('invalid-argument', `${field} has an invalid length.`);
  }
  return normalized;
}

function requireStringList(value, field, { maxItems, maxItemLength }) {
  if (!Array.isArray(value) || value.length > maxItems) {
    throw new HttpsError('invalid-argument', `${field} must be a list of at most ${maxItems} strings.`);
  }
  const normalized = value.map((item, index) => requireString(
    item,
    `${field}[${index}]`,
    { maxLength: maxItemLength },
  ));
  return [...new Set(normalized)];
}

function parseTimestamp(value, field, { nullable = false } = {}) {
  if (nullable && value === null) return null;
  if (value instanceof Timestamp) return value;
  if (typeof value === 'string' || typeof value === 'number') {
    const date = new Date(value);
    if (!Number.isNaN(date.getTime())) return Timestamp.fromDate(date);
  }
  if (value && typeof value === 'object') {
    const seconds = value.seconds ?? value._seconds;
    const nanoseconds = value.nanoseconds ?? value._nanoseconds ?? 0;
    if (Number.isInteger(seconds) && Number.isInteger(nanoseconds)) {
      try {
        return new Timestamp(seconds, nanoseconds);
      } catch (_) {
        // Fall through to the common validation error.
      }
    }
  }
  throw new HttpsError('invalid-argument', `${field} must be a valid timestamp${nullable ? ' or null' : ''}.`);
}

function timestampToIso(value, field) {
  if (value instanceof Timestamp) return value.toDate().toISOString();
  if (value && typeof value.toDate === 'function') return value.toDate().toISOString();
  throw new HttpsError('internal', `${field} is missing from a trusted registration.`);
}

function validateEventId(value) {
  const eventId = requireString(value, 'eventId', { maxLength: 128 });
  if (eventId.includes('/')) {
    throw new HttpsError('invalid-argument', 'eventId must be a single document id.');
  }
  return eventId;
}

function validateRequestId(value) {
  const requestId = requireString(value, 'requestId', { maxLength: 128 });
  if (requestId.includes('/')) {
    throw new HttpsError('invalid-argument', 'requestId must not contain a slash.');
  }
  return requestId;
}

async function requireOrganizer(uid) {
  const user = await db.collection('users').doc(uid).get();
  if (!user.exists || user.get('role') !== 'organizer') {
    throw new HttpsError('permission-denied', 'A trusted server-provisioned organizer role is required.');
  }
}

function registrationId(eventId, uid) {
  return `registration-${eventId}-${uid}`;
}

function idempotencyId(eventId, uid, requestId) {
  return `${eventId}_${uid}_${requestId}`;
}

function responseFromRegistration(eventId, id, registration, registeredCount) {
  const response = {
    registrationId: id,
    status: registration.get('status'),
    registeredCount,
    createdAt: timestampToIso(registration.get('createdAt'), 'createdAt'),
  };
  const qrNonce = registration.get('qrNonce');
  if (typeof qrNonce === 'string' && qrNonce.length > 0) response.qrNonce = qrNonce;
  return response;
}

function mirrorCallableRegistration(transaction, nestedRef, registration, eventId, uid, registeredCount) {
  const createdAt = registration.get('createdAt') || Timestamp.now();
  const updatedAt = registration.get('updatedAt') || createdAt;
  const qrNonce = registration.get('qrNonce');
  transaction.set(nestedRef, {
    eventId,
    userUid: uid,
    status: registration.get('status'),
    qrNonce: typeof qrNonce === 'string' && qrNonce.length > 0
      ? qrNonce
      : FieldValue.delete(),
    createdAt,
    updatedAt,
    registeredCount,
  }, { merge: true });
}

function savedIdempotentResponse(snapshot, fallback) {
  const response = snapshot.get('response');
  return response && typeof response === 'object' ? response : fallback;
}

async function deleteCollectionInBatches(collectionRef, { idPrefix = null } = {}) {
  const pageSize = 400;
  while (true) {
    let query = collectionRef.orderBy(FieldPath.documentId()).limit(pageSize);
    if (idPrefix !== null) {
      query = query.startAt(idPrefix).endAt(`${idPrefix}\uf8ff`);
    }
    const snapshot = await query.get();
    const documents = (snapshot.docs || []).filter((document) =>
      idPrefix === null || document.id.startsWith(idPrefix),
    );
    if (documents.length === 0) break;

    const batch = db.batch();
    for (const document of documents) batch.delete(document.ref);
    await batch.commit();
    if (documents.length < pageSize) break;
  }
}

exports.publishPublicEvent = onCall(async (request) => {
  const uid = requireAuth(request);
  const data = requireMap(request.data);
  const eventInput = requireMap(data.event, 'event');
  if (Object.keys(data).some((key) => !['event', 'isPublished'].includes(key))) {
    throw new HttpsError('invalid-argument', 'Only event and isPublished are accepted.');
  }
  if (typeof data.isPublished !== 'boolean') {
    throw new HttpsError('invalid-argument', 'isPublished must be a boolean.');
  }
  if (Object.keys(eventInput).some((key) => !EVENT_FIELDS.has(key))) {
    throw new HttpsError('invalid-argument', 'Event contains a non-public or unsupported field.');
  }

  const eventId = validateEventId(eventInput.id);
  const title = requireString(eventInput.title, 'event.title', { maxLength: 200 });
  const description = requireString(eventInput.description ?? '', 'event.description', {
    maxLength: 5000,
    allowEmpty: true,
  });
  const location = requireString(eventInput.location ?? '', 'event.location', {
    maxLength: 500,
    allowEmpty: true,
  });
  const latitude = eventInput.latitude ?? null;
  const longitude = eventInput.longitude ?? null;
  if ((latitude === null) !== (longitude === null) ||
      (latitude !== null && (!Number.isFinite(latitude) || latitude < -90 || latitude > 90)) ||
      (longitude !== null && (!Number.isFinite(longitude) || longitude < -180 || longitude > 180))) {
    throw new HttpsError('invalid-argument', 'event GPS coordinates must be a valid pair.');
  }
  const organizingEntity = requireString(
    eventInput.organizingEntity ?? '',
    'event.organizingEntity',
    { maxLength: 200, allowEmpty: true },
  );
  const purpose = requireString(eventInput.purpose ?? '', 'event.purpose', {
    maxLength: 2000,
    allowEmpty: true,
  });
  const objectives = requireStringList(eventInput.objectives ?? [], 'event.objectives', {
    maxItems: 10,
    maxItemLength: 500,
  });
  const targetAudience = requireString(
    eventInput.targetAudience ?? '',
    'event.targetAudience',
    { maxLength: 300, allowEmpty: true },
  );
  const tracks = requireStringList(eventInput.tracks ?? [], 'event.tracks', {
    maxItems: 20,
    maxItemLength: 120,
  });
  const country = requireString(eventInput.country ?? '', 'event.country', {
    maxLength: 100,
    allowEmpty: true,
  });
  const city = requireString(eventInput.city ?? '', 'event.city', {
    maxLength: 100,
    allowEmpty: true,
  });
  const startsAt = parseTimestamp(eventInput.startsAt, 'event.startsAt');
  const endsAt = parseTimestamp(eventInput.endsAt, 'event.endsAt');
  const registrationClosesAt = parseTimestamp(
    eventInput.registrationClosesAt ?? null,
    'event.registrationClosesAt',
    { nullable: true },
  );
  if (endsAt.toMillis() <= startsAt.toMillis()) {
    throw new HttpsError('invalid-argument', 'event.endsAt must be after event.startsAt.');
  }
  if (registrationClosesAt && registrationClosesAt.toMillis() > startsAt.toMillis()) {
    throw new HttpsError('invalid-argument', 'event.registrationClosesAt cannot be after event.startsAt.');
  }
  if (!Number.isInteger(eventInput.capacity) || eventInput.capacity < 1 || eventInput.capacity > 100000) {
    throw new HttpsError('invalid-argument', 'event.capacity must be an integer from 1 to 100000.');
  }
  if (!Number.isInteger(eventInput.roomCount) || eventInput.roomCount < 0 || eventInput.roomCount > 100000) {
    throw new HttpsError('invalid-argument', 'event.roomCount must be a non-negative integer.');
  }
  const eventType = requireString(eventInput.eventType, 'event.eventType', { maxLength: 40 });
  if (!EVENT_TYPES.has(eventType)) {
    throw new HttpsError('invalid-argument', 'event.eventType is unsupported.');
  }
  if (typeof eventInput.qrEnabled !== 'boolean' || typeof eventInput.publicRegistrationEnabled !== 'boolean') {
    throw new HttpsError('invalid-argument', 'event.qrEnabled and event.publicRegistrationEnabled must be booleans.');
  }
  const status = requireString(eventInput.status, 'event.status', { maxLength: 40 });
  if (!['draft', 'active', 'completed', 'archived'].includes(status)) {
    throw new HttpsError('invalid-argument', 'event.status is unsupported.');
  }
  if (data.isPublished && status !== 'active') {
    throw new HttpsError('failed-precondition', 'Only active events can be published.');
  }

  const eventRef = db.collection(PUBLIC_EVENTS).doc(eventId);
  const controlRef = db.collection(EVENT_CONTROL).doc(eventId);
  const userRef = db.collection('users').doc(uid);
  const now = Timestamp.now();
  const publicFields = {
    id: eventId,
    title,
    description,
    startsAt,
    endsAt,
    registrationClosesAt,
    location,
    latitude,
    longitude,
    organizingEntity,
    purpose,
    objectives,
    targetAudience,
    tracks,
    country,
    city,
    capacity: eventInput.capacity,
    eventType,
    roomCount: eventInput.roomCount,
    qrEnabled: eventInput.qrEnabled,
    publicRegistrationEnabled: eventInput.publicRegistrationEnabled,
    status,
    isPublished: data.isPublished,
    updatedAt: now,
  };

  const result = await db.runTransaction(async (transaction) => {
    const [userSnapshot, eventSnapshot, controlSnapshot] = await Promise.all([
      transaction.get(userRef), transaction.get(eventRef), transaction.get(controlRef),
    ]);
    if (!userSnapshot.exists || userSnapshot.get('role') !== 'organizer') {
      throw new HttpsError('permission-denied', 'A trusted server-provisioned organizer role is required.');
    }
    if (controlSnapshot.exists && controlSnapshot.get('ownerUid') !== uid) {
      throw new HttpsError('permission-denied', 'Only the event owner can update this publication.');
    }
    const existingCount = eventSnapshot.exists && Number.isInteger(eventSnapshot.get('registeredCount'))
      ? eventSnapshot.get('registeredCount')
      : 0;
    if (eventInput.capacity < existingCount) {
      throw new HttpsError('failed-precondition', 'Capacity cannot be lower than confirmed registrations.');
    }
    const createdAt = eventSnapshot.exists && eventSnapshot.get('createdAt')
      ? eventSnapshot.get('createdAt')
      : now;
    transaction.set(eventRef, {
      ...publicFields,
      createdAt,
      registeredCount: existingCount,
    }, { merge: true });
    const controlUpdate = {
      eventId,
      ownerUid: uid,
      createdAt: controlSnapshot.exists ? controlSnapshot.get('createdAt') : now,
      updatedAt: now,
    };
    if (!data.isPublished && controlSnapshot.exists &&
        controlSnapshot.get('sessionAttachmentsEnabled') === true) {
      controlUpdate.sessionAttachmentsEnabled = false;
    }
    transaction.set(controlRef, controlUpdate, { merge: true });
    return { eventId, isPublished: data.isPublished, registeredCount: existingCount };
  });

  return result;
});

exports.registerForPublicEvent = onCall(async (request) => {
  const uid = requireAuth(request);
  const data = requireMap(request.data);
  if (Object.keys(data).some((key) => !['eventId', 'requestId'].includes(key))) {
    throw new HttpsError('invalid-argument', 'Only eventId and requestId are accepted.');
  }
  const eventId = validateEventId(data.eventId);
  const requestId = validateRequestId(data.requestId);
  const eventRef = db.collection(PUBLIC_EVENTS).doc(eventId);
  const registrationRef = db.collection(PARTICIPANT_REGISTRATIONS).doc(registrationId(eventId, uid));
  const nestedRegistrationRef = eventRef.collection('registrations').doc(uid);
  const idempotencyRef = db.collection(REGISTRATION_IDEMPOTENCY).doc(idempotencyId(eventId, uid, requestId));

  return db.runTransaction(async (transaction) => {
    const [eventSnapshot, registrationSnapshot, idempotencySnapshot] = await Promise.all([
      transaction.get(eventRef),
      transaction.get(registrationRef),
      transaction.get(idempotencyRef),
    ]);
    if (!eventSnapshot.exists) throw new HttpsError('not-found', 'Public event not found.');

    const event = eventSnapshot.data();
    const currentCount = Number.isInteger(event.registeredCount) ? event.registeredCount : 0;
    const existingRegistration = registrationSnapshot.exists ? registrationSnapshot : null;
    if (idempotencySnapshot.exists) {
      if (!existingRegistration) throw new HttpsError('internal', 'Idempotency record is inconsistent.');
      mirrorCallableRegistration(
        transaction,
        nestedRegistrationRef,
        existingRegistration,
        eventId,
        uid,
        currentCount,
      );
      return savedIdempotentResponse(
        idempotencySnapshot,
        responseFromRegistration(eventId, registrationRef.id, existingRegistration, currentCount),
      );
    }
    if (existingRegistration && existingRegistration.get('status') !== 'cancelled') {
      mirrorCallableRegistration(
        transaction,
        nestedRegistrationRef,
        existingRegistration,
        eventId,
        uid,
        currentCount,
      );
      const response = responseFromRegistration(eventId, registrationRef.id, existingRegistration, currentCount);
      transaction.create(idempotencyRef, {
        eventId, uid, requestId, registrationId: registrationRef.id,
        status: existingRegistration.get('status'), response,
        createdAt: FieldValue.serverTimestamp(),
      });
      return response;
    }
    if (!event.isPublished || !event.publicRegistrationEnabled || event.status !== 'active') {
      throw new HttpsError('failed-precondition', 'Registration is closed for this event.');
    }
    if (event.startsAt && event.startsAt.toMillis() <= Date.now()) {
      throw new HttpsError('failed-precondition', 'Registration is closed after the event starts.');
    }
    if (event.registrationClosesAt && event.registrationClosesAt.toMillis() <= Date.now()) {
      throw new HttpsError('failed-precondition', 'Registration is closed for this event.');
    }
    if (currentCount >= event.capacity) throw new HttpsError('resource-exhausted', 'The event has reached capacity.');

    const qrNonce = crypto.randomBytes(32).toString('base64url');
    const createdAt = Timestamp.now();
    const nextCount = currentCount + 1;
    transaction.set(eventRef, { registeredCount: nextCount }, { merge: true });
    transaction.set(registrationRef, {
      eventId,
      userUid: uid,
      status: 'registered',
      qrNonce,
      createdAt,
    }, { merge: true });
    transaction.set(nestedRegistrationRef, {
      eventId,
      userUid: uid,
      status: 'registered',
      qrNonce,
      createdAt,
      updatedAt: createdAt,
      registeredCount: nextCount,
    }, { merge: true });
    const response = {
      registrationId: registrationRef.id,
      qrNonce,
      status: 'registered',
      registeredCount: nextCount,
      createdAt: createdAt.toDate().toISOString(),
    };
    transaction.create(idempotencyRef, {
      eventId, uid, requestId, registrationId: registrationRef.id,
      status: 'registered', response, createdAt: FieldValue.serverTimestamp(),
    });
    return response;
  });
});

exports.cancelPublicRegistration = onCall(async (request) => {
  const uid = requireAuth(request);
  const data = requireMap(request.data);
  if (Object.keys(data).some((key) => !['eventId', 'requestId'].includes(key))) {
    throw new HttpsError('invalid-argument', 'Only eventId and requestId are accepted.');
  }
  const eventId = validateEventId(data.eventId);
  const requestId = validateRequestId(data.requestId);
  const eventRef = db.collection(PUBLIC_EVENTS).doc(eventId);
  const registrationRef = db.collection(PARTICIPANT_REGISTRATIONS).doc(registrationId(eventId, uid));
  const nestedRegistrationRef = eventRef.collection('registrations').doc(uid);
  const idempotencyRef = db.collection(REGISTRATION_IDEMPOTENCY)
    .doc(idempotencyId(eventId, uid, `cancel-${requestId}`));

  return db.runTransaction(async (transaction) => {
    const [eventSnapshot, registrationSnapshot, idempotencySnapshot] = await Promise.all([
      transaction.get(eventRef), transaction.get(registrationRef), transaction.get(idempotencyRef),
    ]);
    if (!eventSnapshot.exists || !registrationSnapshot.exists) {
      throw new HttpsError('not-found', 'Registration not found.');
    }
    const registration = registrationSnapshot.data();
    const currentCount = Number.isInteger(eventSnapshot.get('registeredCount'))
      ? eventSnapshot.get('registeredCount')
      : 0;
    if (idempotencySnapshot.exists) {
      mirrorCallableRegistration(
        transaction,
        nestedRegistrationRef,
        registrationSnapshot,
        eventId,
        uid,
        currentCount,
      );
      return savedIdempotentResponse(idempotencySnapshot, {
        registrationId: registrationRef.id,
        status: idempotencySnapshot.get('status'),
        registeredCount: currentCount,
      });
    }
    const status = registration.status;
    if (status === 'used') throw new HttpsError('failed-precondition', 'A used registration cannot be cancelled.');
    if (status !== 'registered' && status !== 'cancelled') {
      throw new HttpsError('failed-precondition', 'Registration is not cancellable.');
    }
    const nextCount = status === 'cancelled' ? currentCount : Math.max(0, currentCount - 1);
    const updatedAt = Timestamp.now();
    if (status === 'registered') {
      transaction.set(eventRef, { registeredCount: nextCount, updatedAt }, { merge: true });
      transaction.update(registrationRef, {
        eventId,
        status: 'cancelled',
        qrNonce: FieldValue.delete(),
        updatedAt,
      });
    }
    transaction.set(nestedRegistrationRef, {
      eventId,
      userUid: uid,
      status: 'cancelled',
      qrNonce: FieldValue.delete(),
      createdAt: registration.createdAt || updatedAt,
      updatedAt,
      registeredCount: nextCount,
    }, { merge: true });
    const response = {
      registrationId: registrationRef.id,
      status: 'cancelled',
      registeredCount: nextCount,
    };
    transaction.create(idempotencyRef, {
      eventId,
      uid,
      requestId,
      operation: 'cancel',
      status: 'cancelled',
      registeredCount: nextCount,
      response,
      createdAt: FieldValue.serverTimestamp(),
    });
    return response;
  });
});

exports.getOrganizerEventSummary = onCall(async (request) => {
  const uid = requireAuth(request);
  await requireOrganizer(uid);
  const data = requireMap(request.data);
  const eventId = validateEventId(data.eventId);
  const [eventSnapshot, controlSnapshot] = await Promise.all([
    db.collection(PUBLIC_EVENTS).doc(eventId).get(),
    db.collection(EVENT_CONTROL).doc(eventId).get(),
  ]);
  if (!eventSnapshot.exists) throw new HttpsError('not-found', 'Public event not found.');
  if (!controlSnapshot.exists || controlSnapshot.get('ownerUid') !== uid) {
    throw new HttpsError('permission-denied', 'Only the event owner can read this summary.');
  }
  const event = eventSnapshot.data();
  const capacity = Number.isInteger(event.capacity) ? event.capacity : 0;
  const registeredCount = Number.isInteger(event.registeredCount) ? event.registeredCount : 0;
  return { eventId, capacity, registeredCount, remainingCapacity: Math.max(0, capacity - registeredCount) };
});

exports.cleanupExpiredSessionAttachmentsDaily = onSchedule({
  schedule: 'every day 02:00',
  timeZone: 'UTC',
}, async () => cleanupExpiredSessionAttachments({
  bucket: getStorage().bucket(),
  firestore: db,
}));

// An explicit hard-delete of the public event requests an immediate privacy purge.
exports.cleanupDeletedPublicEventSessionAttachments = onDocumentDeleted({
  document: 'public_events/{eventId}',
  retry: true,
}, async (event) => {
  const eventId = event.params.eventId;
  const controlRef = db.collection(EVENT_CONTROL).doc(eventId);
  const controlSnapshot = await controlRef.get();
  if (controlSnapshot.exists && controlSnapshot.get('sessionAttachmentsEnabled') === true) {
    await controlRef.update({
      sessionAttachmentsEnabled: false,
      updatedAt: FieldValue.serverTimestamp(),
    });
  }
  await cleanupSessionAttachmentsForEvent({
    bucket: getStorage().bucket(),
    firestore: db,
    eventId,
  });
  await deleteCollectionInBatches(
    db.collection(PUBLIC_EVENTS).doc(eventId).collection('registrations'),
  );
  await deleteCollectionInBatches(
    db.collection(PARTICIPANT_REGISTRATIONS),
    { idPrefix: `registration-${eventId}-` },
  );
  await deleteCollectionInBatches(
    db.collection(REGISTRATION_IDEMPOTENCY),
    { idPrefix: `${eventId}_` },
  );
  if (controlSnapshot.exists) await controlRef.delete();
  return { eventId, purged: true };
});
