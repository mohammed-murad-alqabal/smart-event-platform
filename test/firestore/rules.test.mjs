import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import test, { after, before, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  collection,
  deleteField,
  deleteDoc,
  doc,
  documentId,
  getDoc,
  getDocs,
  orderBy,
  query,
  runTransaction,
  setDoc,
  Timestamp,
  updateDoc,
  where,
  writeBatch,
  serverTimestamp,
} from 'firebase/firestore';

const currentDirectory = path.dirname(fileURLToPath(import.meta.url));
const rules = await readFile(
  path.resolve(currentDirectory, '../../firestore.rules'),
  'utf8',
);
let environment;

before(async () => {
  environment = await initializeTestEnvironment({
    projectId: 'demo-smart-event-platform',
    firestore: { rules },
  });
});

after(async () => {
  await environment?.cleanup();
});

beforeEach(async () => {
  await environment.clearFirestore();
});

function validRecord(uid, overrides = {}) {
  const now = Timestamp.fromDate(new Date('2026-11-03T12:00:00.000Z'));
  return {
    owner_uid: uid,
    entityType: 'ticket',
    entityId: 'ticket-1',
    payload: { id: 'ticket-1', owner_uid: uid, status: 'issued' },
    payloadJson: JSON.stringify({
      id: 'ticket-1',
      owner_uid: uid,
      status: 'issued',
    }),
    deleted: false,
    updatedAt: now,
    createdAt: now,
    syncId: 'sync-1',
    ...overrides,
  };
}

function recordRef(db, uid, id = 'record-1') {
  return doc(db, 'users', uid, 'sync_records', id);
}

const future = (hours = 24) => Timestamp.fromDate(
  new Date(Date.now() + hours * 60 * 60 * 1000),
);

function publicEvent(eventId, overrides = {}) {
  const now = Timestamp.now();
  return {
    id: eventId,
    title: 'Public event',
    description: 'Description',
    startsAt: future(24),
    endsAt: future(26),
    registrationClosesAt: null,
    location: 'Room A',
    latitude: null,
    longitude: null,
    organizingEntity: 'Example Foundation',
    purpose: 'Provide a venue for learning.',
    objectives: ['Share knowledge'],
    targetAudience: 'Students',
    tracks: ['AI'],
    country: 'Saudi Arabia',
    city: 'Riyadh',
    capacity: 5,
    eventType: 'conference',
    roomCount: 1,
    qrEnabled: true,
    publicRegistrationEnabled: true,
    status: 'active',
    isPublished: true,
    registeredCount: 0,
    createdAt: now,
    updatedAt: now,
    ...overrides,
  };
}

function eventRef(db, eventId) {
  return doc(db, 'public_events', eventId);
}

function registrationRef(db, eventId, uid) {
  return doc(db, 'public_events', eventId, 'registrations', uid);
}

function registrationData(eventId, uid, overrides = {}) {
  return {
    eventId,
    userUid: uid,
    status: 'registered',
    qrNonce: 'participant-generated-nonce-0123456789',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    registeredCount: 1,
    ...overrides,
  };
}

async function seedUser(uid, role) {
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'users', uid), { role });
  });
}

async function seedEvent(eventId, data = publicEvent(eventId)) {
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(eventRef(context.firestore(), eventId), data);
  });
}

async function reserve(db, eventId, uid) {
  const targetEvent = eventRef(db, eventId);
  const targetRegistration = registrationRef(db, eventId, uid);
  return runTransaction(db, async (transaction) => {
    const eventSnapshot = await transaction.get(targetEvent);
    const registrationSnapshot = await transaction.get(targetRegistration);
    assert.ok(eventSnapshot.exists());
    const event = eventSnapshot.data();
    const existing = registrationSnapshot.data();
    if (existing?.status === 'registered') return existing;
    if (event.registeredCount >= event.capacity) throw new Error('full');
    const nextCount = event.registeredCount + 1;
    transaction.update(targetEvent, {
      registeredCount: nextCount,
      updatedAt: serverTimestamp(),
    });
    transaction.set(
      targetRegistration,
      registrationData(eventId, uid, {
        registeredCount: nextCount,
      }),
    );
    return { status: 'registered', registeredCount: nextCount };
  });
}

async function cancel(db, eventId, uid) {
  const targetEvent = eventRef(db, eventId);
  const targetRegistration = registrationRef(db, eventId, uid);
  return runTransaction(db, async (transaction) => {
    const eventSnapshot = await transaction.get(targetEvent);
    const registrationSnapshot = await transaction.get(targetRegistration);
    assert.ok(eventSnapshot.exists());
    assert.ok(registrationSnapshot.exists());
    const event = eventSnapshot.data();
    const registration = registrationSnapshot.data();
    if (registration.status === 'cancelled') return event.registeredCount;
    if (registration.status !== 'registered' || event.registeredCount < 1) {
      throw new Error('invalid');
    }
    const nextCount = event.registeredCount - 1;
    transaction.update(targetEvent, {
      registeredCount: nextCount,
      updatedAt: serverTimestamp(),
    });
    transaction.update(targetRegistration, {
      status: 'cancelled',
      qrNonce: deleteField(),
      updatedAt: serverTimestamp(),
      registeredCount: nextCount,
    });
    return nextCount;
  });
}

test('allows only the owner to read and write a valid UID sync record', async () => {
  const ownerDb = environment.authenticatedContext('owner-a').firestore();
  const otherDb = environment.authenticatedContext('owner-b').firestore();
  const reference = recordRef(ownerDb, 'owner-a');

  await assertSucceeds(setDoc(reference, validRecord('owner-a')));
  await assertSucceeds(getDoc(reference));
  await assertSucceeds(
    getDocs(
      query(
        collection(ownerDb, 'users', 'owner-a', 'sync_records'),
        where('owner_uid', '==', 'owner-a'),
        orderBy(documentId()),
      ),
    ),
  );
  await assertFails(getDoc(recordRef(otherDb, 'owner-a')));
  await assertFails(
    getDocs(collection(otherDb, 'users', 'owner-a', 'sync_records')),
  );
});

test('rejects sync record owner, payload, and entity tampering', async () => {
  const db = environment.authenticatedContext('owner-a').firestore();
  await assertFails(
    setDoc(recordRef(db, 'owner-a'), validRecord('owner-a', { owner_uid: 'owner-b' })),
  );
  await assertFails(
    setDoc(
      recordRef(db, 'owner-a', 'record-2'),
      validRecord('owner-a', {
        entityType: 'admin_role',
        payload: { owner_uid: 'owner-a' },
      }),
    ),
  );
  await assertFails(
    setDoc(
      recordRef(db, 'owner-a', 'record-3'),
      validRecord('owner-a', {
        payload: { id: 'ticket-1', owner_uid: 'owner-b' },
      }),
    ),
  );
});

test('prevents sync schema changes, hard delete, and updatedAt rollback', async () => {
  const db = environment.authenticatedContext('owner-a').firestore();
  const reference = recordRef(db, 'owner-a');
  await assertSucceeds(setDoc(reference, validRecord('owner-a')));
  await assertFails(updateDoc(reference, { updatedAt: Timestamp.fromMillis(1) }));
  await assertFails(updateDoc(reference, { unexpectedField: true }));
  await assertFails(deleteDoc(reference));
});

test('uses syncId as timestamp tie breaker and rejects older identifiers', async () => {
  const db = environment.authenticatedContext('owner-a').firestore();
  const reference = recordRef(db, 'owner-a');
  await assertSucceeds(setDoc(reference, validRecord('owner-a')));
  await assertSucceeds(updateDoc(reference, { syncId: 'sync-2' }));
  await assertFails(updateDoc(reference, { syncId: 'sync-0' }));
});

test('ticket status is monotonic and used status cannot regress', async () => {
  const db = environment.authenticatedContext('owner-a').firestore();
  const reference = recordRef(db, 'owner-a');
  await assertSucceeds(setDoc(reference, validRecord('owner-a')));

  const used = validRecord('owner-a', {
    payload: { id: 'ticket-1', owner_uid: 'owner-a', status: 'used' },
    payloadJson: JSON.stringify({
      id: 'ticket-1', owner_uid: 'owner-a', status: 'used',
    }),
    updatedAt: Timestamp.fromMillis(1),
    syncId: 'sync-0',
  });
  await assertSucceeds(updateDoc(reference, used));
  const regression = validRecord('owner-a', {
    payload: { id: 'ticket-1', owner_uid: 'owner-a', status: 'issued' },
    payloadJson: JSON.stringify({
      id: 'ticket-1', owner_uid: 'owner-a', status: 'issued',
    }),
    updatedAt: future(1000),
    syncId: 'sync-newer',
  });
  await assertFails(updateDoc(reference, regression));
  await assertFails(updateDoc(reference, { ...used, deleted: true }));
});

test('rejects unauthenticated sync access', async () => {
  const db = environment.unauthenticatedContext().firestore();
  const reference = recordRef(db, 'owner-a');
  await assertFails(getDoc(reference));
  await assertFails(setDoc(reference, validRecord('owner-a')));
});

test('organizer creates catalog and ownership control atomically; public read is published-only', async () => {
  await seedUser('organizer-a', 'organizer');
  const db = environment.authenticatedContext('organizer-a').firestore();
  const eventId = 'published-event';
  const event = publicEvent(eventId, { latitude: 24.7136, longitude: 46.6753 });
  const control = doc(db, 'public_event_control', eventId);

  await assertSucceeds(runTransaction(db, async (transaction) => {
    transaction.set(eventRef(db, eventId), {
      ...event,
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
    transaction.set(control, {
      eventId,
      ownerUid: 'organizer-a',
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
  }));
  assert.equal((await getDoc(eventRef(db, eventId))).data().registeredCount, 0);
  await assertFails(updateDoc(eventRef(db, eventId), {
    objectives: ['Valid objective', 12],
    updatedAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(eventRef(db, eventId), {
    latitude: 91,
    updatedAt: serverTimestamp(),
  }));

  const unpublishedId = 'draft-event';
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(
      eventRef(context.firestore(), unpublishedId),
      publicEvent(unpublishedId, { isPublished: false, status: 'draft' }),
    );
  });
  const participant = environment.authenticatedContext('participant-a').firestore();
  await assertSucceeds(getDoc(eventRef(participant, eventId)));
  await assertSucceeds(
    getDocs(query(collection(participant, 'public_events'), where('isPublished', '==', true))),
  );
  await assertFails(getDoc(eventRef(participant, unpublishedId)));
  await assertFails(getDocs(collection(participant, 'public_events')));
  await assertFails(setDoc(eventRef(participant, 'client-event'), event));
  const leakingId = 'public-event-with-owner-leak';
  await assertFails(runTransaction(db, async (transaction) => {
    transaction.set(eventRef(db, leakingId), {
      ...publicEvent(leakingId),
      organizerUid: 'organizer-a',
    });
    transaction.set(doc(db, 'public_event_control', leakingId), {
      eventId: leakingId,
      ownerUid: 'organizer-a',
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
  }));
});

test('participant counter cannot change without its own registration in the same transaction', async () => {
  await seedUser('participant-a', 'participant');
  await seedEvent('atomic-event');
  const db = environment.authenticatedContext('participant-a').firestore();
  await assertFails(updateDoc(eventRef(db, 'atomic-event'), {
    registeredCount: 1,
    updatedAt: Timestamp.now(),
  }));
  await assertFails(setDoc(
    registrationRef(db, 'atomic-event', 'participant-a'),
    registrationData('atomic-event', 'participant-a'),
  ));
  await assertFails(reserve(db, 'atomic-event', 'someone-else'));
  await assertSucceeds(reserve(db, 'atomic-event', 'participant-a'));
  assert.equal((await getDoc(eventRef(db, 'atomic-event'))).data().registeredCount, 1);
  const own = await getDoc(registrationRef(db, 'atomic-event', 'participant-a'));
  assert.equal(own.data().status, 'registered');
});

test('stale atomic batch cannot overwrite a newer count or claim a seat', async () => {
  await seedUser('participant-a', 'participant');
  await seedUser('participant-b', 'participant');
  await seedEvent('stale-batch-event', publicEvent('stale-batch-event', { capacity: 3 }));
  const first = environment.authenticatedContext('participant-a').firestore();
  const second = environment.authenticatedContext('participant-b').firestore();
  const staleSnapshot = await getDoc(eventRef(second, 'stale-batch-event'));
  const staleCount = staleSnapshot.data().registeredCount;
  await assertSucceeds(reserve(first, 'stale-batch-event', 'participant-a'));

  const batch = writeBatch(second);
  batch.update(eventRef(second, 'stale-batch-event'), {
    registeredCount: staleCount + 1,
    updatedAt: serverTimestamp(),
  });
  batch.set(
    registrationRef(second, 'stale-batch-event', 'participant-b'),
    registrationData('stale-batch-event', 'participant-b', {
      registeredCount: staleCount + 1,
    }),
  );
  await assertFails(batch.commit());
  assert.equal((await getDoc(eventRef(first, 'stale-batch-event'))).data().registeredCount, 1);
  await assertFails(getDoc(registrationRef(first, 'stale-batch-event', 'participant-b')));
});

test('transaction cannot pair a valid count increment with a mismatched registration snapshot', async () => {
  await seedUser('participant-a', 'participant');
  await seedEvent('mismatched-registration-event');
  const db = environment.authenticatedContext('participant-a').firestore();
  await assertFails(runTransaction(db, async (transaction) => {
    const snapshot = await transaction.get(eventRef(db, 'mismatched-registration-event'));
    transaction.update(eventRef(db, 'mismatched-registration-event'), {
      registeredCount: snapshot.data().registeredCount + 1,
      updatedAt: serverTimestamp(),
    });
    transaction.set(
      registrationRef(db, 'mismatched-registration-event', 'participant-a'),
      registrationData('wrong-event-id', 'participant-a', { registeredCount: 99 }),
    );
  }));
  assert.equal((await getDoc(eventRef(db, 'mismatched-registration-event'))).data().registeredCount, 0);
  const registration = await getDoc(
    registrationRef(db, 'mismatched-registration-event', 'participant-a'),
  );
  assert.equal(registration.exists(), false);
});

test('registration documents are exact-owner get only and never listable', async () => {
  await seedUser('participant-a', 'participant');
  await seedEvent('private-registration-event', publicEvent('private-registration-event', {
    registeredCount: 1,
  }));
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(
      registrationRef(context.firestore(), 'private-registration-event', 'participant-a'),
      registrationData('private-registration-event', 'participant-a'),
    );
  });
  const owner = environment.authenticatedContext('participant-a').firestore();
  const other = environment.authenticatedContext('participant-b').firestore();
  await assertSucceeds(getDoc(registrationRef(owner, 'private-registration-event', 'participant-a')));
  await assertFails(getDoc(registrationRef(other, 'private-registration-event', 'participant-a')));
  await assertFails(getDocs(collection(owner, 'public_events', 'private-registration-event', 'registrations')));
  await assertFails(getDoc(doc(owner, 'public_event_control', 'private-registration-event')));
});

test('concurrent bookings cannot exceed capacity and a participant cannot book as organizer', async () => {
  await seedUser('participant-a', 'participant');
  await seedUser('participant-b', 'participant');
  await seedUser('organizer-a', 'organizer');
  await seedEvent('one-seat-event', publicEvent('one-seat-event', { capacity: 1 }));
  const participantA = environment.authenticatedContext('participant-a').firestore();
  const participantB = environment.authenticatedContext('participant-b').firestore();
  const organizer = environment.authenticatedContext('organizer-a').firestore();
  const results = await Promise.allSettled([
    reserve(participantA, 'one-seat-event', 'participant-a'),
    reserve(participantB, 'one-seat-event', 'participant-b'),
  ]);
  assert.equal(results.filter((result) => result.status === 'fulfilled').length, 1);
  assert.equal(results.filter((result) => result.status === 'rejected').length, 1);
  assert.equal((await getDoc(eventRef(participantA, 'one-seat-event'))).data().registeredCount, 1);
  await assertFails(reserve(organizer, 'one-seat-event', 'organizer-a'));
});

test('parallel retries for the same UID create one registration and one count', async () => {
  await seedUser('participant-a', 'participant');
  await seedEvent('same-uid-event', publicEvent('same-uid-event', { capacity: 4 }));
  const db = environment.authenticatedContext('participant-a').firestore();
  const results = await Promise.allSettled([
    reserve(db, 'same-uid-event', 'participant-a'),
    reserve(db, 'same-uid-event', 'participant-a'),
  ]);
  assert.equal(results.length, 2);
  assert.ok(results.some((result) => result.status === 'fulfilled'));
  assert.equal(
    (await getDoc(eventRef(db, 'same-uid-event'))).data().registeredCount,
    1,
  );
  await assertSucceeds(
    getDoc(registrationRef(db, 'same-uid-event', 'participant-a')),
  );
});

test('cancel decrements once atomically; repeated cancellation is idempotent', async () => {
  await seedUser('participant-a', 'participant');
  await seedEvent('cancel-event', publicEvent('cancel-event', { capacity: 2 }));
  const db = environment.authenticatedContext('participant-a').firestore();
  await assertSucceeds(reserve(db, 'cancel-event', 'participant-a'));
  await assertSucceeds(cancel(db, 'cancel-event', 'participant-a'));
  assert.equal((await getDoc(eventRef(db, 'cancel-event'))).data().registeredCount, 0);
  const cancelled = await getDoc(registrationRef(db, 'cancel-event', 'participant-a'));
  assert.equal(cancelled.data().status, 'cancelled');
  await assertSucceeds(cancel(db, 'cancel-event', 'participant-a'));
  assert.equal((await getDoc(eventRef(db, 'cancel-event'))).data().registeredCount, 0);
});

test('cancelled participant may reserve again and the count advances exactly once', async () => {
  await seedUser('participant-a', 'participant');
  await seedEvent('rebook-event', publicEvent('rebook-event', { capacity: 2 }));
  const db = environment.authenticatedContext('participant-a').firestore();
  await assertSucceeds(reserve(db, 'rebook-event', 'participant-a'));
  await assertSucceeds(cancel(db, 'rebook-event', 'participant-a'));
  await assertSucceeds(reserve(db, 'rebook-event', 'participant-a'));
  assert.equal((await getDoc(eventRef(db, 'rebook-event'))).data().registeredCount, 1);
  const registration = await getDoc(registrationRef(db, 'rebook-event', 'participant-a'));
  assert.equal(registration.data().status, 'registered');
});

test('a participant may still cancel their own registration after the owner unpublishes', async () => {
  await seedUser('participant-a', 'participant');
  await seedUser('organizer-a', 'organizer');
  await seedEvent('unpublished-cancel-event');
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'public_event_control', 'unpublished-cancel-event'), {
      eventId: 'unpublished-cancel-event',
      ownerUid: 'organizer-a',
      createdAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
      sessionAttachmentsEnabled: true,
      sessionAttachmentsConsentVersion: 'v1',
      sessionAttachmentsConsentedAt: Timestamp.now(),
    });
  });
  const participant = environment.authenticatedContext('participant-a').firestore();
  const organizer = environment.authenticatedContext('organizer-a').firestore();
  await assertSucceeds(reserve(participant, 'unpublished-cancel-event', 'participant-a'));
  const unpublishBatch = writeBatch(organizer);
  unpublishBatch.update(eventRef(organizer, 'unpublished-cancel-event'), {
    isPublished: false,
    updatedAt: serverTimestamp(),
  });
  unpublishBatch.update(doc(organizer, 'public_event_control', 'unpublished-cancel-event'), {
    sessionAttachmentsEnabled: false,
    updatedAt: serverTimestamp(),
  });
  await assertSucceeds(unpublishBatch.commit());
  assert.equal(
    (await getDoc(doc(organizer, 'public_event_control', 'unpublished-cancel-event')))
      .data().sessionAttachmentsEnabled,
    false,
  );
  await assertSucceeds(getDoc(eventRef(participant, 'unpublished-cancel-event')));
  await assertSucceeds(cancel(participant, 'unpublished-cancel-event', 'participant-a'));
  assert.equal((await getDoc(eventRef(organizer, 'unpublished-cancel-event'))).data().registeredCount, 0);
});

test('organizer can read only their ownership control, not participant registration lists', async () => {
  await seedUser('organizer-a', 'organizer');
  await seedUser('organizer-b', 'organizer');
  await seedEvent('summary-event', publicEvent('summary-event', { registeredCount: 1 }));
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'public_event_control', 'summary-event'), {
      eventId: 'summary-event',
      ownerUid: 'organizer-a',
      createdAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    });
    await setDoc(
      registrationRef(context.firestore(), 'summary-event', 'participant-a'),
      registrationData('summary-event', 'participant-a'),
    );
  });
  const owner = environment.authenticatedContext('organizer-a').firestore();
  const otherOrganizer = environment.authenticatedContext('organizer-b').firestore();
  const participant = environment.authenticatedContext('participant-a').firestore();
  await assertSucceeds(getDoc(doc(owner, 'public_event_control', 'summary-event')));
  await assertFails(getDoc(doc(otherOrganizer, 'public_event_control', 'summary-event')));
  await assertFails(getDocs(collection(owner, 'public_event_control')));
  await assertFails(getDocs(collection(owner, 'public_events', 'summary-event', 'registrations')));
  await assertFails(getDoc(registrationRef(owner, 'summary-event', 'participant-a')));
  await assertSucceeds(getDoc(eventRef(participant, 'summary-event')));
});
test('catalog and registration timestamps must be assigned by Firestore', async () => {
  await seedUser('organizer-a', 'organizer');
  await seedUser('participant-a', 'participant');
  await seedEvent('server-time-event');
  const organizer = environment.authenticatedContext('organizer-a').firestore();
  const participant = environment.authenticatedContext('participant-a').firestore();
  const eventId = 'client-timestamp-publication';
  const badEvent = publicEvent(eventId);

  await assertFails(runTransaction(organizer, async (transaction) => {
    transaction.set(eventRef(organizer, eventId), badEvent);
    transaction.set(doc(organizer, 'public_event_control', eventId), {
      eventId,
      ownerUid: 'organizer-a',
      createdAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    });
  }));

  await assertFails(runTransaction(participant, async (transaction) => {
    const targetEvent = eventRef(participant, 'server-time-event');
    const targetRegistration = registrationRef(
      participant,
      'server-time-event',
      'participant-a',
    );
    const snapshot = await transaction.get(targetEvent);
    transaction.update(targetEvent, {
      registeredCount: snapshot.data().registeredCount + 1,
      updatedAt: serverTimestamp(),
    });
    transaction.set(
      targetRegistration,
      registrationData('server-time-event', 'participant-a', {
        createdAt: Timestamp.now(),
        updatedAt: Timestamp.now(),
      }),
    );
  }));
  assert.equal(
    (await getDoc(eventRef(participant, 'server-time-event'))).data().registeredCount,
    0,
  );
  await assertSucceeds(reserve(participant, 'server-time-event', 'participant-a'));
});
