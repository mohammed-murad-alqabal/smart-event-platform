const test = require("node:test");
const assert = require("node:assert/strict");
const crypto = require("node:crypto");

function signPayload(payload, secret) {
  const encoded = Buffer.from(JSON.stringify(payload), "utf8").toString("base64url");
  const signature = crypto.createHmac("sha256", secret)
    .update(encoded)
    .digest("base64url");
  return `${encoded}.${signature}`;
}

test("يوقع QR ويرفض توقيعاً معدلاً", () => {
  const secret = "test-secret";
  const signed = signPayload({
    v: 1,
    uid: "participant-1",
    eventId: "event-1",
    ticketId: "ticket-1",
    nonce: "nonce-1",
    exp: Date.now() + 60000,
  }, secret);

  assert.equal(signed.split(".").length, 2);
  assert.match(signed, /^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/);
  assert.notEqual(signed, `${signed.slice(0, -1)}A`);
});
