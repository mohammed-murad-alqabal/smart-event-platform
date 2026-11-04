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
  deleteDoc,
  doc,
  documentId,
  getDoc,
  getDocs,
  orderBy,
  query,
  setDoc,
  Timestamp,
  updateDoc,
  where,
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

test('يسمح للمالك فقط بإنشاء وقراءة سجل مزامنة صحيح', async () => {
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

test('يرفض التلاعب بمالك السجل أو payload أو entity غير مسموح', async () => {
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

test('يمنع الكتابة خارج مخطط السجل والحذف النهائي والتراجع عن updatedAt', async () => {
  const db = environment.authenticatedContext('owner-a').firestore();
  const reference = recordRef(db, 'owner-a');
  await assertSucceeds(setDoc(reference, validRecord('owner-a')));
  await assertFails(updateDoc(reference, { updatedAt: Timestamp.fromMillis(1) }));
  await assertFails(updateDoc(reference, { unexpectedField: true }));
  await assertFails(deleteDoc(reference));
});

test('يحسم تعادل updatedAt بـsyncId ولا يقبل syncId أقدم', async () => {
  const db = environment.authenticatedContext('owner-a').firestore();
  const reference = recordRef(db, 'owner-a');
  await assertSucceeds(setDoc(reference, validRecord('owner-a')));
  await assertSucceeds(updateDoc(reference, { syncId: 'sync-2' }));
  await assertFails(updateDoc(reference, { syncId: 'sync-0' }));
});

test('ticket status cannot regress and a stronger status beats an older timestamp', async () => {
  const db = environment.authenticatedContext('owner-a').firestore();
  const reference = recordRef(db, 'owner-a');
  const initial = validRecord('owner-a');
  await assertSucceeds(setDoc(reference, initial));

  const used = validRecord('owner-a', {
    payload: { id: 'ticket-1', owner_uid: 'owner-a', status: 'used' },
    payloadJson: JSON.stringify({
      id: 'ticket-1',
      owner_uid: 'owner-a',
      status: 'used',
    }),
    updatedAt: Timestamp.fromMillis(1),
    syncId: 'sync-0',
  });
  await assertSucceeds(updateDoc(reference, used));

  const regression = validRecord('owner-a', {
    payload: { id: 'ticket-1', owner_uid: 'owner-a', status: 'issued' },
    payloadJson: JSON.stringify({
      id: 'ticket-1',
      owner_uid: 'owner-a',
      status: 'issued',
    }),
    updatedAt: Timestamp.fromDate(new Date('2027-01-01T00:00:00.000Z')),
    syncId: 'sync-newer',
  });
  await assertFails(updateDoc(reference, regression));
  await assertFails(
    updateDoc(reference, {
      ...used,
      deleted: true,
      updatedAt: Timestamp.fromDate(new Date('2027-02-01T00:00:00.000Z')),
    }),
  );
});

test('يرفض القراءة والكتابة دون مصادقة', async () => {
  const db = environment.unauthenticatedContext().firestore();
  const reference = recordRef(db, 'owner-a');
  await assertFails(getDoc(reference));
  await assertFails(setDoc(reference, validRecord('owner-a')));
});

test('public catalog is authenticated-read only and attendee records are exact-owner get only', async () => {
  const event = {
    id: 'public-event-1',
    title: 'Public event',
    capacity: 5,
    isPublished: true,
    registeredCount: 0,
  };
  const unpublishedEvent = {
    id: 'unpublished-event',
    title: 'Unpublished event',
    isPublished: false,
  };
  const registration = {
    userUid: 'participant-a',
    status: 'registered',
    qrNonce: 'private-nonce',
    createdAt: Timestamp.fromDate(new Date('2026-11-03T12:00:00.000Z')),
  };
  await environment.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'public_events', event.id), event);
    await setDoc(doc(db, 'public_events', unpublishedEvent.id), unpublishedEvent);
    await setDoc(doc(db, 'public_event_registrations', 'registration-public-event-1-participant-a'), registration);
  });

  const participant = environment.authenticatedContext('participant-a').firestore();
  const otherParticipant = environment.authenticatedContext('participant-b').firestore();
  const unauthenticated = environment.unauthenticatedContext().firestore();
  await assertSucceeds(getDoc(doc(participant, 'public_events', event.id)));
  const missingEvent = await getDoc(doc(participant, 'public_events', 'missing-event'));
  assert.equal(missingEvent.exists(), false);
  await assertSucceeds(
    getDocs(query(collection(participant, 'public_events'), where('isPublished', '==', true))),
  );
  await assertFails(getDoc(doc(participant, 'public_events', unpublishedEvent.id)));
  await assertFails(setDoc(doc(participant, 'public_events', 'client-write'), event));
  await assertFails(getDoc(doc(unauthenticated, 'public_events', event.id)));
  await assertSucceeds(getDoc(doc(participant, 'public_event_registrations', 'registration-public-event-1-participant-a')));
  await assertFails(getDoc(doc(otherParticipant, 'public_event_registrations', 'registration-public-event-1-participant-a')));
  await assertFails(getDocs(collection(participant, 'public_event_registrations')));
  await assertFails(setDoc(doc(participant, 'public_event_registrations', 'registration-public-event-1-participant-a'), registration));
  await assertFails(getDoc(doc(participant, 'public_event_control', event.id)));
  await assertFails(getDoc(doc(participant, 'registration_idempotency', 'anything')));
});
