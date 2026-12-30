const assert = require("node:assert/strict");
const test = require("node:test");

const {
  allowsSecretlessBootstrap,
  matchesAdminBootstrapSecret,
} = require("../admin_bootstrap_secret");

const expectedSecret = "a".repeat(32);

test("accepts only a valid-length matching bootstrap secret", () => {
  assert.equal(matchesAdminBootstrapSecret(expectedSecret, expectedSecret), true);
  assert.equal(matchesAdminBootstrapSecret("", expectedSecret), false);
  assert.equal(matchesAdminBootstrapSecret("wrong-secret", expectedSecret), false);
  assert.equal(matchesAdminBootstrapSecret("short", "short"), false);
});

test("allows a blank bootstrap value only in the Functions Emulator", () => {
  assert.equal(allowsSecretlessBootstrap("", true), true);
  assert.equal(allowsSecretlessBootstrap("", false), false);
  assert.equal(allowsSecretlessBootstrap(undefined, true), false);
  assert.equal(allowsSecretlessBootstrap(" ", true), false);
});
