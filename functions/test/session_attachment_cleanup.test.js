'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { Timestamp } = require('firebase-admin/firestore');
const {
  RETENTION_MS,
  cleanupExpiredSessionAttachments,
  cleanupSessionAttachmentsForEvent,
} = require('../session_attachment_cleanup');

function fakeFirestore(eventSnapshot) {
  const getCalls = [];
  return {
    getCalls,
    collection(name) {
      assert.equal(name, 'public_events');
      return {
        doc(eventId) {
          return {
            async get() {
              getCalls.push(eventId);
              return eventSnapshot;
            },
          };
        },
      };
    },
  };
}

function eventSnapshot({ exists = true, endsAt } = {}) {
  return {
    exists,
    get(field) {
      assert.equal(field, 'endsAt');
      return endsAt;
    },
  };
}

function fakeFile(name, deletions) {
  return {
    name,
    async delete(options) {
      assert.deepEqual(options, { ignoreNotFound: true });
      deletions.push(name);
    },
  };
}

test('deletes attachments at the 90-day expiry boundary', async () => {
  const nowMillis = Date.UTC(2026, 10, 12);
  const deleted = [];
  const listedOptions = [];
  const bucket = {
    async getFiles(options) {
      listedOptions.push(options);
      return [[
        fakeFile('events/event-1/session_attachments/one.pdf', deleted),
        fakeFile('events/event-1/session_attachments/nested/two.png', deleted),
      ], null];
    },
  };
  const firestore = fakeFirestore(eventSnapshot({
    endsAt: Timestamp.fromMillis(nowMillis - RETENTION_MS),
  }));

  const result = await cleanupSessionAttachmentsForEvent({
    bucket, firestore, eventId: 'event-1', nowMillis, pageSize: 2,
  });

  assert.deepEqual(result, {
    disposition: 'expired', filesListed: 2, filesDeleted: 2,
  });
  assert.deepEqual(deleted, [
    'events/event-1/session_attachments/one.pdf',
    'events/event-1/session_attachments/nested/two.png',
  ]);
  assert.deepEqual(listedOptions, [{
    prefix: 'events/event-1/session_attachments/',
    maxResults: 2,
    autoPaginate: false,
  }]);
});

test('deletes attachments immediately when the public event is missing', async () => {
  const deleted = [];
  const bucket = {
    async getFiles() {
      return [[fakeFile('events/gone/session_attachments/a.bin', deleted)], null];
    },
  };
  const firestore = fakeFirestore(eventSnapshot({ exists: false }));

  const result = await cleanupSessionAttachmentsForEvent({
    bucket, firestore, eventId: 'gone', nowMillis: 0,
  });

  assert.deepEqual(result, {
    disposition: 'missing', filesListed: 1, filesDeleted: 1,
  });
  assert.equal(deleted.length, 1);
});

test('keeps attachments when the valid event end time has not expired', async () => {
  let listCalls = 0;
  const nowMillis = Date.UTC(2026, 10, 12);
  const bucket = {
    async getFiles() {
      listCalls += 1;
      return [[], null];
    },
  };
  const firestore = fakeFirestore(eventSnapshot({
    endsAt: Timestamp.fromMillis(nowMillis - RETENTION_MS + 1),
  }));

  const result = await cleanupSessionAttachmentsForEvent({
    bucket, firestore, eventId: 'active', nowMillis,
  });

  assert.deepEqual(result, {
    disposition: 'not-expired', filesListed: 0, filesDeleted: 0,
  });
  assert.equal(listCalls, 0);
});

test('keeps attachments when endsAt is missing or invalid', async (t) => {
  for (const [label, endsAt] of [
    ['missing', undefined],
    ['invalid', '2026-01-01T00:00:00Z'],
  ]) {
    await t.test(label, async () => {
      let listCalls = 0;
      const bucket = {
        async getFiles() {
          listCalls += 1;
          return [[], null];
        },
      };
      const firestore = fakeFirestore(eventSnapshot({ endsAt }));

      const result = await cleanupSessionAttachmentsForEvent({
        bucket, firestore, eventId: 'bad-date', nowMillis: Number.MAX_SAFE_INTEGER,
      });

      assert.deepEqual(result, {
        disposition: 'invalid-endsAt', filesListed: 0, filesDeleted: 0,
      });
      assert.equal(listCalls, 0);
    });
  }
});

test('ignores objects outside the exact attachment path', async () => {
  const deleted = [];
  const bucket = {
    async getFiles() {
      return [[
        fakeFile('events/event-2/session_attachments/file.pdf', deleted),
        fakeFile('events/event-2/session_attachments-extra/not-an-attachment', deleted),
        fakeFile('events/event-2/other/file.pdf', deleted),
        fakeFile('events/event-2/session_attachments/', deleted),
        fakeFile('events/event-20/session_attachments/file.pdf', deleted),
      ], null];
    },
  };
  const firestore = fakeFirestore(eventSnapshot({ exists: false }));

  const result = await cleanupSessionAttachmentsForEvent({
    bucket, firestore, eventId: 'event-2', nowMillis: 0,
  });

  assert.deepEqual(result, {
    disposition: 'missing', filesListed: 1, filesDeleted: 1,
  });
  assert.deepEqual(deleted, ['events/event-2/session_attachments/file.pdf']);
});

test('paginates getFiles with bounded maxResults and deletes every eligible page', async () => {
  const deleted = [];
  const calls = [];
  const bucket = {
    async getFiles(options) {
      calls.push({ ...options });
      if (!options.pageToken) {
        return [[fakeFile('events/paged/session_attachments/first', deleted)], {
          pageToken: 'page-2',
        }];
      }
      assert.equal(options.pageToken, 'page-2');
      return [[fakeFile('events/paged/session_attachments/second', deleted)], null];
    },
  };
  const firestore = fakeFirestore(eventSnapshot({ exists: false }));

  const result = await cleanupSessionAttachmentsForEvent({
    bucket, firestore, eventId: 'paged', nowMillis: 0, pageSize: 1,
  });

  assert.equal(result.filesListed, 2);
  assert.equal(result.filesDeleted, 2);
  assert.deepEqual(deleted, [
    'events/paged/session_attachments/first',
    'events/paged/session_attachments/second',
  ]);
  assert.deepEqual(calls, [
    {
      prefix: 'events/paged/session_attachments/',
      maxResults: 1,
      autoPaginate: false,
    },
    {
      prefix: 'events/paged/session_attachments/',
      maxResults: 1,
      autoPaginate: false,
      pageToken: 'page-2',
    },
  ]);
});

test('the scheduled sweep re-reads each event and cleans only expired event files', async () => {
  const nowMillis = Date.UTC(2026, 10, 12);
  const deleted = [];
  const events = new Map([
    ['expired', Timestamp.fromMillis(nowMillis - RETENTION_MS)],
    ['active', Timestamp.fromMillis(nowMillis)],
  ]);
  const documents = [...events.keys()].map((id) => ({ id }));
  const firestore = {
    collection(name) {
      assert.equal(name, 'public_events');
      return {
        orderBy() {
          return {
            limit(size) {
              assert.equal(size, 3);
              return { async get() { return { docs: documents }; } };
            },
          };
        },
        doc(eventId) {
          return {
            async get() {
              return {
                exists: events.has(eventId),
                get(field) {
                  assert.equal(field, 'endsAt');
                  return events.get(eventId);
                },
              };
            },
          };
        },
      };
    },
  };
  const bucket = {
    async getFiles({ prefix }) {
      if (prefix === 'events/expired/session_attachments/') {
        return [[
          fakeFile('events/expired/session_attachments/agenda.pdf', deleted),
        ], null];
      }
      return [[], null];
    },
  };

  const result = await cleanupExpiredSessionAttachments({
    bucket,
    firestore,
    nowMillis,
    storagePageSize: 10,
    firestorePageSize: 3,
  });

  assert.deepEqual(result, {
    eventsScanned: 2,
    eventsExpired: 1,
    eventsMissing: 0,
    eventsRetained: 1,
    filesListed: 1,
    filesDeleted: 1,
  });
  assert.deepEqual(deleted, ['events/expired/session_attachments/agenda.pdf']);
});
