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
  listAll,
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
  sessionId = 'session-1',
  attachmentId = 'attachment-1',
  extension = 'pdf',
) {
  return `events/${targetEventId}/session_attachments/${sessionId}/${attachmentId}.${extension}`;
}

function customMetadata(
  targetEventId = eventId,
  sessionId = 'session-1',
  attachmentId = 'attachment-1',
  extension = 'pdf',
  fileName = `materials.${extension}`,
  overrides = {},
) {
  return {
    eventId: targetEventId,
    sessionId,
    attachmentId,
    extension,
    sha256: 'a'.repeat(64),
    fileName,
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
    sessionId = 'session-1',
    attachmentId = 'attachment-1',
    extension = 'pdf',
    size = 3,
    type = contentType(extension),
    fileName = `materials.${extension}`,
    metadata = customMetadata(
      targetEventId,
      sessionId,
      attachmentId,
      extension,
      fileName,
    ),
  } = {},
) {
  const target = ref(
    storage,
    objectPath(targetEventId, sessionId, attachmentId, extension),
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
  assert.equal(
    (await listAll(ref(ownerStorage, `events/${eventId}/session_attachments/session-1`))).items.length,
    1,
  );
  await assertFails(upload(otherOrganizerStorage));

  await environment.withSecurityRulesDisabled(async (context) => {
    await updateDoc(doc(context.firestore(), 'public_event_control', eventId), {
      sessionAttachmentsEnabled: false,
      updatedAt: Timestamp.now(),
    });
  });
  await assertFails(upload(ownerStorage, { attachmentId: 'after-revoke' }));
  const participantStorage = environment
    .authenticatedContext(participantUid)
    .storage();
  await assertFails(
    listAll(ref(participantStorage, `events/${eventId}/session_attachments/session-1`)),
  );
  await assertFails(getBytes(ref(participantStorage, objectPath())));
});

test('registered participants can read while consent is enabled; cancelled and unregistered users cannot', async () => {
  await seedEvent();
  const ownerStorage = environment.authenticatedContext(ownerUid).storage();
  await assertSucceeds(upload(ownerStorage));

  const participantStorage = environment
    .authenticatedContext(participantUid)
    .storage();
  await assertSucceeds(getBytes(ref(participantStorage, objectPath())));
  assert.equal(
    (await listAll(ref(participantStorage, `events/${eventId}/session_attachments/session-1`))).items.length,
    1,
  );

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
  await assertFails(
    listAll(ref(cancelledStorage, `events/${eventId}/session_attachments/session-1`)),
  );
});

test('participant storage access requires registration UID and event fields to match the document path', async () => {
  await seedEvent();
  const ownerStorage = environment.authenticatedContext(ownerUid).storage();
  await assertSucceeds(upload(ownerStorage));

  await environment.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(
      doc(db, 'public_events', eventId, 'registrations', 'mismatched-uid'),
      { eventId, userUid: 'someone-else', status: 'registered' },
    );
    await setDoc(
      doc(db, 'public_events', eventId, 'registrations', 'mismatched-event'),
      { eventId: 'another-event', userUid: 'mismatched-event', status: 'registered' },
    );
  });

  for (const uid of ['mismatched-uid', 'mismatched-event']) {
    const storage = environment.authenticatedContext(uid).storage();
    await assertFails(getBytes(ref(storage, objectPath())));
    await assertFails(
      listAll(ref(storage, `events/${eventId}/session_attachments/session-1`)),
    );
  }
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
    metadata: customMetadata(
      eventId,
      'session-1',
      'wrong-id',
      'pdf',
      'materials.pdf',
    ),
  }));
  await assertFails(upload(ownerStorage, {
    attachmentId: 'wrong-session-metadata',
    metadata: customMetadata(
      eventId,
      'other-session',
      'wrong-session-metadata',
      'pdf',
      'materials.pdf',
    ),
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
