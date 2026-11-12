'use strict';

const { FieldPath, Timestamp } = require('firebase-admin/firestore');

const PUBLIC_EVENTS = 'public_events';
const STORAGE_EVENT_ROOT = 'events';
const ATTACHMENT_FOLDER = 'session_attachments';
const RETENTION_MS = 90 * 24 * 60 * 60 * 1000;
const DEFAULT_STORAGE_PAGE_SIZE = 500;
const DEFAULT_FIRESTORE_PAGE_SIZE = 200;
const MAX_PAGE_SIZE = 1000;

function validateEventId(eventId) {
  if (typeof eventId !== 'string' || eventId.trim() === '' || eventId.includes('/')) {
    throw new TypeError('eventId must be a non-empty document id.');
  }
  return eventId;
}

function validatePageSize(pageSize, fieldName) {
  if (!Number.isInteger(pageSize) || pageSize < 1 || pageSize > MAX_PAGE_SIZE) {
    throw new RangeError(`${fieldName} must be an integer between 1 and ${MAX_PAGE_SIZE}.`);
  }
  return pageSize;
}

function getEndsAtMillis(value) {
  if (!(value instanceof Timestamp)) return null;
  try {
    const millis = value.toMillis();
    return Number.isFinite(millis) ? millis : null;
  } catch (_) {
    return null;
  }
}

/**
 * Deletes only objects below events/{eventId}/session_attachments/. A hard
 * deletion of the public event record is an explicit privacy request and
 * purges its files immediately; otherwise an extant event is retained until
 * 90 days after its valid endsAt Timestamp. Dependencies are injected for tests.
 */
async function cleanupSessionAttachmentsForEvent({
  bucket,
  firestore,
  eventId,
  nowMillis = Date.now(),
  retentionMs = RETENTION_MS,
  pageSize = DEFAULT_STORAGE_PAGE_SIZE,
}) {
  validateEventId(eventId);
  validatePageSize(pageSize, 'pageSize');
  if (!bucket || typeof bucket.getFiles !== 'function') {
    throw new TypeError('bucket.getFiles is required.');
  }
  if (!firestore || typeof firestore.collection !== 'function') {
    throw new TypeError('firestore.collection is required.');
  }
  if (!Number.isFinite(nowMillis) || !Number.isFinite(retentionMs) || retentionMs < 0) {
    throw new TypeError('nowMillis and retentionMs must be finite, and retentionMs cannot be negative.');
  }

  let snapshot;
  try {
    snapshot = await firestore.collection(PUBLIC_EVENTS).doc(eventId).get();
  } catch (_) {
    throw new Error('Failed to read the public event retention record.');
  }

  let disposition;
  if (!snapshot.exists) {
    disposition = 'missing';
  } else {
    const endsAtMillis = getEndsAtMillis(snapshot.get('endsAt'));
    if (endsAtMillis === null) {
      return { disposition: 'invalid-endsAt', filesListed: 0, filesDeleted: 0 };
    }
    if (nowMillis < endsAtMillis + retentionMs) {
      return { disposition: 'not-expired', filesListed: 0, filesDeleted: 0 };
    }
    disposition = 'expired';
  }

  const prefix = `${STORAGE_EVENT_ROOT}/${eventId}/${ATTACHMENT_FOLDER}/`;
  let pageToken;
  let filesListed = 0;
  let filesDeleted = 0;
  const seenTokens = new Set();

  do {
    const options = {
      prefix,
      maxResults: pageSize,
      autoPaginate: false,
    };
    if (pageToken) options.pageToken = pageToken;

    let result;
    try {
      result = await bucket.getFiles(options);
    } catch (_) {
      throw new Error('Failed to list session attachment objects.');
    }
    const [files = [], nextQuery] = result;

    for (const file of files) {
      // Treat the Storage listing as untrusted: never delete a result outside
      // this event's exact attachment prefix, including sibling path prefixes.
      if (!file || typeof file.name !== 'string' ||
          !file.name.startsWith(prefix) || file.name.length === prefix.length) {
        continue;
      }
      filesListed += 1;
      try {
        await file.delete({ ignoreNotFound: true });
        filesDeleted += 1;
      } catch (_) {
        // Avoid bubbling provider errors that may contain an object name.
        throw new Error('Failed to delete a session attachment object.');
      }
    }

    const nextToken = nextQuery && typeof nextQuery.pageToken === 'string'
      ? nextQuery.pageToken
      : null;
    if (!nextToken) break;
    if (seenTokens.has(nextToken) || nextToken === pageToken) {
      throw new Error('Storage pagination returned a repeated page token.');
    }
    seenTokens.add(nextToken);
    pageToken = nextToken;
  } while (true);

  return { disposition, filesListed, filesDeleted };
}

/**
 * Daily sweep. Firestore is paginated as well, and each event is re-read before
 * any Storage listing so deletions or end-date changes are handled safely.
 */
async function cleanupExpiredSessionAttachments({
  bucket,
  firestore,
  nowMillis = Date.now(),
  storagePageSize = DEFAULT_STORAGE_PAGE_SIZE,
  firestorePageSize = DEFAULT_FIRESTORE_PAGE_SIZE,
}) {
  validatePageSize(storagePageSize, 'storagePageSize');
  validatePageSize(firestorePageSize, 'firestorePageSize');

  let cursor;
  const totals = {
    eventsScanned: 0,
    eventsExpired: 0,
    eventsMissing: 0,
    eventsRetained: 0,
    filesListed: 0,
    filesDeleted: 0,
  };

  while (true) {
    let query = firestore.collection(PUBLIC_EVENTS)
      .orderBy(FieldPath.documentId())
      .limit(firestorePageSize);
    if (cursor) query = query.startAfter(cursor);

    let page;
    try {
      page = await query.get();
    } catch (_) {
      throw new Error('Failed to read a page of public events for retention cleanup.');
    }
    const documents = page.docs || [];
    if (documents.length === 0) break;

    for (const document of documents) {
      const result = await cleanupSessionAttachmentsForEvent({
        bucket,
        firestore,
        eventId: document.id,
        nowMillis,
        pageSize: storagePageSize,
      });
      totals.eventsScanned += 1;
      if (result.disposition === 'expired') totals.eventsExpired += 1;
      else if (result.disposition === 'missing') totals.eventsMissing += 1;
      else totals.eventsRetained += 1;
      totals.filesListed += result.filesListed;
      totals.filesDeleted += result.filesDeleted;
    }

    cursor = documents[documents.length - 1];
    if (documents.length < firestorePageSize) break;
  }

  return totals;
}

module.exports = {
  RETENTION_MS,
  cleanupExpiredSessionAttachments,
  cleanupSessionAttachmentsForEvent,
};
