const crypto = require("node:crypto");

function matchesAdminBootstrapSecret(suppliedSecret, expectedSecret) {
  const suppliedBytes = Buffer.from(suppliedSecret);
  const expectedBytes = Buffer.from(expectedSecret);
  return expectedBytes.length >= 32 &&
    suppliedBytes.length === expectedBytes.length &&
    crypto.timingSafeEqual(suppliedBytes, expectedBytes);
}

function allowsSecretlessBootstrap(rawSecret, isFunctionsEmulator) {
  return isFunctionsEmulator === true && rawSecret === "";
}

module.exports = {
  allowsSecretlessBootstrap,
  matchesAdminBootstrapSecret,
};
