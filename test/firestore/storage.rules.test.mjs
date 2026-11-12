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
  doc,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
} from 'firebase/firestore';
import {
  deleteObject,
  getBytes,
  ref,
  uploadBytes,
} from 'firebase/storage';

const currentDirectory = path.dirname(fileURLToPath(import.meta.url));
const firestoreRules = await readFile(
  path.resolve(currentDirectory, '../../firestore.rules'),
  'utf8',
);
const storageRules = await readFile(
  path.resolve(currentDirectory, '../../storage.rules'),
  'utf8',
);
const projectId = 'demo-smart-event-platform';
const eventId = 'attachment-event';
const ownerUid = 'organizer-a';
const participantUid = 'participant-a';
const maxAttachmentSize = 25 * 1024 * 1024;
let environment;

before(async () => {
  environment = await initializeTestEnvironment({
    projectId,
    firestore: { rules: firestoreRules },
    storage: { rules: storageRules },
  });
});

after(async () => {
  await environment?.cleanup();
});

beforeEach(async () => {
  await environment.clearFirestore();
  await environment.clearStorage();
});

function objectPath(
  targetEventId = eventId,
  attachmentId = 'attachment-1',
  extension = 'pdf',
) {
  return `events/${targetEventId}/session_attachments/${attachmentId}/${extension}`;
}

function customMetadata(
  targetEventId = eventId,
  attachmentId = 'attachment-1',
  extension = 'pdf',
  overrides = {},
) {
  return {
    eventId: targetEventId,
    attachmentId,
    extension,
    sha256: 'a'.repeat(64),
    ...overrides,
  };
}

function contentType(extension) {
  return {
    pdf: 'application/pdf',
    ppt: 'application/vnd.ms-powerpoint',
    pptx: 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  }[extension] ?? 'application/octet-stream';
}

async function upload(
  storage,
  {
    targetEventId = eventId,
    attachmentId = 'attachment-1',
    extension = 'pdf',
    size = 3,
    type = contentType(extension),
    metadata = customMetadata(targetEventId, attachmentId, extension),
  } = {},
) {
  const target = ref(
    storage,
    objectPath(targetEventId, attachmentId, extension),
  );
  return uploadBytes(target, new Uint8Array(size), {
    contentType: type,
    customMetadata: metadata,
  });
}

async function seedEvent({ enabled = true, participantStatus = 'registered' } = {}) {
  await environment.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    const now = Timestamp.now();
    await setDoc(doc(db, 'users', ownerUid), { role: 'organizer' });
    await setDoc(doc(db, 'users', 'organizer-b'), { role: 'organizer' });
    await setDoc(doc(db, 'users', participantUid), { role: 'participant' });
    await setDoc(doc(db, 'public_event_control', eventId), {
      eventId,
      ownerUid,
      createdAt: now,
      updatedAt: now,
      sessionAttachmentsEnabled: enabled,
      sessionAttachmentsConsentVersion: 'v1',
      sessionAttachmentsConsentedAt: now,
    });
    await setDoc(
      doc(db, 'public_events', eventId, 'registrations', participantUid),
      {
        eventId,
        userUid: participantUid,
        status: participantStatus,
      },
    );
  });
}

test('only the owner can grant and withdraw event attachment consent', async () => {
  await seedEvent({ enabled: false });
  const ownerDb = environment.authenticatedContext(ownerUid).firestore();
  const otherOrganizerDb = environment
    .authenticatedContext('organizer-b')
    .firestore();
  const participantDb = environment.authenticatedContext(participantUid).firestore();
  const control = doc(ownerDb, 'public_event_control', eventId);

  await assertSucceeds(updateDoc(control, {
    sessionAttachmentsEnabled: true,
    sessionAttachmentsConsentVersion: 'v1',
    sessionAttachmentsConsentedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(
    doc(otherOrganizerDb, 'public_event_control', eventId),
    { sessionAttachmentsEnabled: false, updatedAt: serverTimestamp() },
  ));
  await assertFails(updateDoc(
    doc(participantDb, 'public_event_control', eventId),
    { sessionAttachmentsEnabled: false, updatedAt: serverTimestamp() },
  ));
  await assertSucceeds(updateDoc(control, {
    sessionAttachmentsEnabled: false,
    updatedAt: serverTimestamp(),
  }));
});

test('the owner can upload allowed declared metadata only while consent is enabled', async () => {
  await seedEvent();
  const ownerStorage = environment.authenticatedContext(ownerUid).storage();
  const otherOrganizerStorage = environment
    .authenticatedContext('organizer-b')
    .storage();

  await assertSucceeds(upload(ownerStorage));
  await assertSucceeds(getBytes(ref(ownerStorage, objectPath())));
  await assertFails(upload(otherOrganizerStorage));

  await environment.withSecurityRulesDisabled(async (context) => {
    await updateDoc(doc(context.firestore(), 'public_event_control', eventId), {
      sessionAttachmentsEnabled: false,
      updatedAt: Timestamp.now(),
    });
  });
  await assertFails(upload(ownerStorage, { attachmentId: 'after-revoke' }));
});

test('registered participants can read while consent is enabled; cancelled and unregistered users cannot', async () => {
  await seedEvent();
  const ownerStorage = environment.authenticatedContext(ownerUid).storage();
  await assertSucceeds(upload(ownerStorage));

  const participantStorage = environment
    .authenticatedContext(participantUid)
    .storage();
  await assertSucceeds(getBytes(ref(participantStorage, objectPath())));

  const outsiderStorage = environment
    .authenticatedContext('participant-b')
    .storage();
  await assertFails(getBytes(ref(outsiderStorage, objectPath())));

  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(
      doc(context.firestore(), 'public_events', eventId, 'registrations', 'cancelled-user'),
      { eventId, userUid: 'cancelled-user', status: 'cancelled' },
    );
  });
  const cancelledStorage = environment
    .authenticatedContext('cancelled-user')
    .storage();
  await assertFails(getBytes(ref(cancelledStorage, objectPath())));
});

test('owner can remove an old object after consent is withdrawn', async () => {
  await seedEvent({ enabled: false });
  const object = objectPath();
  await environment.withSecurityRulesDisabled(async (context) => {
    await upload(context.storage(), { targetEventId: eventId });
  });

  const ownerStorage = environment.authenticatedContext(ownerUid).storage();
  const participantStorage = environment
    .authenticatedContext(participantUid)
    .storage();
  await assertSucceeds(getBytes(ref(ownerStorage, object)));
  await assertFails(getBytes(ref(participantStorage, object)));
  await assertSucceeds(deleteObject(ref(ownerStorage, object)));
});

test('rejects mismatched metadata, unsupported content type, and files over 25 MiB', async () => {
  await seedEvent();
  const ownerStorage = environment.authenticatedContext(ownerUid).storage();

  await assertFails(upload(ownerStorage, {
    attachmentId: 'wrong-type',
    type: 'text/plain',
  }));
  await assertFails(upload(ownerStorage, {
    attachmentId: 'wrong-extension',
    extension: 'exe',
  }));
  await assertFails(upload(ownerStorage, {
    attachmentId: 'wrong-event-metadata',
    metadata: customMetadata(eventId, 'wrong-id', 'pdf'),
  }));
  await assertFails(upload(ownerStorage, {
    attachmentId: 'too-large',
    size: maxAttachmentSize + 1,
  }));
  await assertSucceeds(upload(ownerStorage, {
    attachmentId: 'at-limit',
    size: maxAttachmentSize,
  }));
});
