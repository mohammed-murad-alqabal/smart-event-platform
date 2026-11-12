import test, { after, before, beforeEach } from 'node:test';
import assert from 'node:assert/strict';

const PROJECT_ID = 'demo-smart-event-platform';
const AUTH_URL = 'http://127.0.0.1:9099';
const FIRESTORE_URL = 'http://127.0.0.1:8080';
const FUNCTIONS_URL = `http://127.0.0.1:5001/${PROJECT_ID}/us-central1`;

if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST) {
  throw new Error('Run with firebase emulators:exec (Auth, Firestore and Functions) for demo-smart-event-platform.');
}
if (!process.env.FIREBASE_STORAGE_EMULATOR_HOST) {
  throw new Error('Run with the Storage Emulator enabled for demo-smart-event-platform.');
}
if (process.env.GCLOUD_PROJECT && process.env.GCLOUD_PROJECT !== PROJECT_ID) {
  throw new Error(`Refusing non-demo project: ${process.env.GCLOUD_PROJECT}`);
}
process.env.GCLOUD_PROJECT = PROJECT_ID;
const { initializeApp } = await import('firebase-admin/app');
const { getFirestore, Timestamp } = await import('firebase-admin/firestore');
const { getStorage } = await import('firebase-admin/storage');
const adminApp = initializeApp({ projectId: PROJECT_ID });
const adminDb = getFirestore(adminApp);
const adminStorage = getStorage(adminApp).bucket(`${PROJECT_ID}.appspot.com`);

let sequence = 0;
function unique(label) {
  sequence += 1;
  return `${label}-${Date.now()}-${sequence}`;
}

async function createAuthUser(role = 'participant') {
  const email = `${unique('user')}@example.test`;
  const password = 'Password123!';
  const response = await fetch(`${AUTH_URL}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  const responseText = await response.text();
  assert.equal(response.ok, true, responseText);
  const auth = JSON.parse(responseText);
  await adminDb.collection('users').doc(auth.localId).set({
    uid: auth.localId,
    role,
    name: role,
    email,
    createdAt: Timestamp.now(),
    updatedAt: Timestamp.now(),
  });
  return { uid: auth.localId, idToken: auth.idToken };
}

async function call(name, idToken, data) {
  const response = await fetch(`${FUNCTIONS_URL}/${name}`, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      authorization: `Bearer ${idToken}`,
    },
    body: JSON.stringify({ data }),
  });
  const body = await response.json();
  if (body.error) {
    const error = new Error(body.error.message || body.error.status);
    error.code = body.error.status;
    throw error;
  }
  assert.equal(response.ok, true, JSON.stringify(body));
  return body.result ?? body.data;
}

function eventInput(id, capacity = 10) {
  return {
    event: {
      id,
      title: 'Public emulator event',
      description: 'A public event used only by Emulator tests.',
      startsAt: '2030-01-01T10:00:00.000Z',
      endsAt: '2030-01-01T12:00:00.000Z',
      registrationClosesAt: null,
      location: 'Emulator Hall',
      latitude: null,
      longitude: null,
      organizingEntity: 'Example Foundation',
      purpose: 'Connect researchers and practitioners.',
      objectives: ['Share knowledge', 'Build partnerships'],
      targetAudience: 'Students and researchers',
      tracks: ['AI', 'Security'],
      country: 'Saudi Arabia',
      city: 'Riyadh',
      capacity,
      eventType: 'conference',
      roomCount: 1,
      qrEnabled: true,
      publicRegistrationEnabled: true,
      status: 'active',
      createdAt: '2030-01-01T09:00:00.000Z',
    },
    isPublished: true,
  };
}

async function clearFirestoreEmulator() {
  const response = await fetch(`${FIRESTORE_URL}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`, {
    method: 'DELETE',
  });
  assert.ok(response.ok || response.status === 404, `Firestore emulator clear failed: ${response.status}`);
}

before(async () => {
  await clearFirestoreEmulator();
});
beforeEach(clearFirestoreEmulator);
after(async () => {
  await clearFirestoreEmulator();
  await adminApp.delete();
});

test('participant cannot publish; organizer publication is whitelisted and has no UID', async () => {
  const participant = await createAuthUser('participant');
  await assert.rejects(
    call('publishPublicEvent', participant.idToken, eventInput(unique('participant-denied'))),
    (error) => error.code === 'PERMISSION_DENIED',
  );

  const organizer = await createAuthUser('organizer');
  const id = unique('whitelist');
  const result = await call('publishPublicEvent', organizer.idToken, eventInput(id));
  assert.deepEqual(result, { eventId: id, isPublished: true, registeredCount: 0 });

  const snapshot = await adminDb.collection('public_events').doc(id).get();
  assert.equal(snapshot.exists, true);
  const publicData = snapshot.data();
  assert.equal(publicData.organizerUid, undefined);
  assert.equal(publicData.ownerUid, undefined);
  assert.deepEqual(publicData.objectives, ['Share knowledge', 'Build partnerships']);
  assert.deepEqual(Object.keys(publicData).sort(), [
    'capacity', 'city', 'country', 'createdAt', 'description', 'endsAt',
    'eventType', 'id', 'isPublished', 'latitude', 'location', 'longitude', 'objectives',
    'organizingEntity', 'publicRegistrationEnabled', 'purpose', 'qrEnabled',
    'registrationClosesAt', 'registeredCount', 'roomCount', 'startsAt',
    'status', 'targetAudience', 'title', 'tracks', 'updatedAt',
  ].sort());

  const unsupportedEvent = eventInput(unique('unsupported-type'));
  unsupportedEvent.event.eventType = 'untrusted-type';
  await assert.rejects(
    call('publishPublicEvent', organizer.idToken, unsupportedEvent),
    (error) => error.code === 'INVALID_ARGUMENT',
  );

  const invalidObjective = eventInput(unique('invalid-objective'));
  invalidObjective.event.objectives = ['Valid objective', 12];
  await assert.rejects(
    call('publishPublicEvent', organizer.idToken, invalidObjective),
    (error) => error.code === 'INVALID_ARGUMENT',
  );

  const invalidCoordinates = eventInput(unique('invalid-gps'));
  invalidCoordinates.event.latitude = 91;
  invalidCoordinates.event.longitude = 46;
  await assert.rejects(
    call('publishPublicEvent', organizer.idToken, invalidCoordinates),
    (error) => error.code === 'INVALID_ARGUMENT',
  );
});

test('capacity one allows exactly one of two concurrent registrations', async () => {
  const organizer = await createAuthUser('organizer');
  const eventId = unique('race');
  await call('publishPublicEvent', organizer.idToken, eventInput(eventId, 1));
  const first = await createAuthUser();
  const second = await createAuthUser();
  const results = await Promise.allSettled([
    call('registerForPublicEvent', first.idToken, { eventId, requestId: 'race-a' }),
    call('registerForPublicEvent', second.idToken, { eventId, requestId: 'race-b' }),
  ]);
  assert.equal(results.filter((result) => result.status === 'fulfilled').length, 1);
  assert.equal(results.filter((result) => result.status === 'rejected').length, 1);
  assert.equal(results.find((result) => result.status === 'rejected').reason.code, 'RESOURCE_EXHAUSTED');
  assert.equal((await adminDb.collection('public_events').doc(eventId).get()).get('registeredCount'), 1);
  const registrations = await adminDb.collection('public_event_registrations').get();
  assert.equal(registrations.size, 1);
});

test('registration is rejected once the event has started', async () => {
  const organizer = await createAuthUser('organizer');
  const participant = await createAuthUser();
  const eventId = unique('already-started');
  const input = eventInput(eventId, 5);
  input.event.startsAt = '2020-01-01T10:00:00.000Z';
  input.event.endsAt = '2020-01-01T12:00:00.000Z';
  input.event.registrationClosesAt = '2019-12-31T23:59:00.000Z';
  await call('publishPublicEvent', organizer.idToken, input);

  await assert.rejects(
    call('registerForPublicEvent', participant.idToken, {
      eventId,
      requestId: 'started-event-attempt',
    }),
    (error) => error.code === 'FAILED_PRECONDITION',
  );
  assert.equal((await adminDb.collection('public_events').doc(eventId).get()).get('registeredCount'), 0);
});

test('publication updates preserve count, enforce ownership and reject undersized capacity', async () => {
  const organizer = await createAuthUser('organizer');
  const otherOrganizer = await createAuthUser('organizer');
  const firstParticipant = await createAuthUser();
  const secondParticipant = await createAuthUser();
  const eventId = unique('update');
  await call('publishPublicEvent', organizer.idToken, eventInput(eventId, 3));
  await call('registerForPublicEvent', firstParticipant.idToken, {
    eventId,
    requestId: 'update-registration-a',
  });
  await call('registerForPublicEvent', secondParticipant.idToken, {
    eventId,
    requestId: 'update-registration-b',
  });
  const firstNestedRegistration = await adminDb
    .collection('public_events')
    .doc(eventId)
    .collection('registrations')
    .doc(firstParticipant.uid)
    .get();
  assert.equal(firstNestedRegistration.get('eventId'), eventId);
  assert.equal(firstNestedRegistration.get('userUid'), firstParticipant.uid);
  assert.equal(firstNestedRegistration.get('status'), 'registered');

  await assert.rejects(
    call('publishPublicEvent', otherOrganizer.idToken, eventInput(eventId, 3)),
    (error) => error.code === 'PERMISSION_DENIED',
  );
  const update = eventInput(eventId, 3);
  update.event.title = 'Updated public title';
  const updated = await call('publishPublicEvent', organizer.idToken, update);
  assert.equal(updated.registeredCount, 2);
  assert.equal((await adminDb.collection('public_events').doc(eventId).get()).get('title'), 'Updated public title');

  await assert.rejects(
    call('publishPublicEvent', organizer.idToken, eventInput(eventId, 1)),
    (error) => error.code === 'FAILED_PRECONDITION',
  );
  await adminDb.collection('public_event_control').doc(eventId).update({
    sessionAttachmentsEnabled: true,
    sessionAttachmentsConsentVersion: 'v1',
    sessionAttachmentsConsentedAt: Timestamp.now(),
  });
  const unpublish = eventInput(eventId, 3);
  unpublish.isPublished = false;
  const result = await call('publishPublicEvent', organizer.idToken, unpublish);
  assert.deepEqual(result, { eventId, isPublished: false, registeredCount: 2 });
  assert.equal((await adminDb.collection('public_events').doc(eventId).get()).get('isPublished'), false);
  assert.equal(
    (await adminDb.collection('public_event_control').doc(eventId).get())
      .get('sessionAttachmentsEnabled'),
    false,
  );
});

test('same requestId is idempotent and does not increment registeredCount twice', async () => {
  const organizer = await createAuthUser('organizer');
  const participant = await createAuthUser();
  const eventId = unique('idempotency');
  await call('publishPublicEvent', organizer.idToken, eventInput(eventId, 3));
  const first = await call('registerForPublicEvent', participant.idToken, { eventId, requestId: 'same-request' });
  const second = await call('registerForPublicEvent', participant.idToken, { eventId, requestId: 'same-request' });
  assert.deepEqual(second, first);
  assert.equal((await adminDb.collection('public_events').doc(eventId).get()).get('registeredCount'), 1);
});

test('cancellation is idempotent and decrements registeredCount only once', async () => {
  const organizer = await createAuthUser('organizer');
  const participant = await createAuthUser();
  const eventId = unique('cancel');
  await call('publishPublicEvent', organizer.idToken, eventInput(eventId, 3));
  const registered = await call('registerForPublicEvent', participant.idToken, { eventId, requestId: 'cancel-request' });
  const cancelRequest = { eventId, requestId: 'cancel-same-request' };
  const first = await call('cancelPublicRegistration', participant.idToken, cancelRequest);
  const second = await call('cancelPublicRegistration', participant.idToken, cancelRequest);
  assert.equal(first.registrationId, registered.registrationId);
  assert.deepEqual(second, first);
  assert.equal((await adminDb.collection('public_events').doc(eventId).get()).get('registeredCount'), 0);
  assert.equal(
    (await adminDb.collection('public_events').doc(eventId)
      .collection('registrations').doc(participant.uid).get()).get('status'),
    'cancelled',
  );
  const originalRetry = await call('registerForPublicEvent', participant.idToken, {
    eventId,
    requestId: 'cancel-request',
  });
  assert.deepEqual(originalRetry, registered);
  assert.equal((await adminDb.collection('public_events').doc(eventId).get()).get('registeredCount'), 0);
  const newReservation = await call('registerForPublicEvent', participant.idToken, {
    eventId,
    requestId: 'new-reservation-after-cancel',
  });
  assert.equal(newReservation.status, 'registered');
  assert.equal((await adminDb.collection('public_events').doc(eventId).get()).get('registeredCount'), 1);
  assert.equal(
    (await adminDb.collection('public_events').doc(eventId)
      .collection('registrations').doc(participant.uid).get()).get('status'),
    'registered',
  );
});

test('organizer summary is owner-scoped and returns no roster or PII', async () => {
  const organizer = await createAuthUser('organizer');
  const otherOrganizer = await createAuthUser('organizer');
  const participant = await createAuthUser();
  const eventId = unique('summary');
  await call('publishPublicEvent', organizer.idToken, eventInput(eventId, 2));
  await call('registerForPublicEvent', participant.idToken, { eventId, requestId: 'summary-request' });
  const summary = await call('getOrganizerEventSummary', organizer.idToken, { eventId });
  assert.deepEqual(Object.keys(summary).sort(), ['capacity', 'eventId', 'registeredCount', 'remainingCapacity'].sort());
  assert.deepEqual(summary, { eventId, capacity: 2, registeredCount: 1, remainingCapacity: 1 });
  await assert.rejects(
    call('getOrganizerEventSummary', otherOrganizer.idToken, { eventId }),
    (error) => error.code === 'PERMISSION_DENIED',
  );
});

test('deleting a public event removes its Storage attachments through the trigger', async () => {
  const owner = await createAuthUser('organizer');
  const participant = await createAuthUser('participant');
  const eventId = unique('delete-attachments');
  const eventRef = adminDb.collection('public_events').doc(eventId);
  await eventRef.set({
    id: eventId,
    endsAt: Timestamp.fromDate(new Date('2030-01-01T12:00:00.000Z')),
  });
  await adminDb.collection('public_event_control').doc(eventId).set({
    eventId,
    ownerUid: owner.uid,
    sessionAttachmentsEnabled: true,
  });
  await eventRef.collection('registrations').doc(participant.uid).set({
    eventId,
    userUid: participant.uid,
    status: 'registered',
    qrNonce: 'test-nonce',
  });
  const topLevelRegistration = adminDb.collection('public_event_registrations')
    .doc(`registration-${eventId}-${participant.uid}`);
  await topLevelRegistration.set({ eventId, userUid: participant.uid, status: 'registered' });
  const idempotencyRecord = adminDb.collection('registration_idempotency')
    .doc(`${eventId}_${participant.uid}_request`);
  await idempotencyRecord.set({ eventId, uid: participant.uid, requestId: 'request' });

  const attachment = adminStorage.file(
    `events/${eventId}/session_attachments/session-1/file-1.pdf`,
  );
  await attachment.save(Buffer.from('%PDF-1.7 emulator cleanup test'), {
    resumable: false,
    metadata: { contentType: 'application/pdf' },
  });
  assert.equal((await attachment.exists())[0], true);

  await eventRef.delete();

  const deadline = Date.now() + 15_000;
  while (Date.now() < deadline && (await attachment.exists())[0]) {
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
  assert.equal(
    (await attachment.exists())[0],
    false,
    'the onDocumentDeleted cleanup trigger should delete the event-scoped object',
  );
  assert.equal((await adminDb.collection('public_event_control').doc(eventId).get()).exists, false);
  assert.equal(
    (await eventRef.collection('registrations').doc(participant.uid).get()).exists,
    false,
  );
  assert.equal((await topLevelRegistration.get()).exists, false);
  assert.equal((await idempotencyRecord.get()).exists, false);
});
