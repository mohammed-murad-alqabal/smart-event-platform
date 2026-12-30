const assert = require("node:assert/strict");

const projectId = "smart-event-platform-63433";
const authBase = "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1";
const functionsBase =
  `http://127.0.0.1:5001/${projectId}/me-central2`;
const firestoreBase =
  `http://127.0.0.1:8080/v1/projects/${projectId}/databases/(default)/documents`;

async function postJson(url, body, idToken) {
  const response = await fetch(url, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      ...(idToken ? { Authorization: `Bearer ${idToken}` } : {}),
    },
    body: JSON.stringify(body),
  });
  return { response, body: await response.json() };
}

async function signUp(email, password) {
  const { response, body } = await postJson(
    `${authBase}/accounts:signUp?key=fake-api-key`,
    { email, password, returnSecureToken: true },
  );
  assert.equal(response.status, 200, JSON.stringify(body));
  return body;
}

async function callFunction(name, idToken, data) {
  return postJson(`${functionsBase}/${name}`, { data }, idToken);
}

function tokenClaims(idToken) {
  return JSON.parse(Buffer.from(idToken.split(".")[1], "base64url").toString());
}

async function main() {
  const suffix = `${Date.now()}-${process.pid}`;
  const adminEmail = `bootstrap-${suffix}@example.test`;
  const adminPassword = `Test-${suffix}-Password!`;
  const organizerEmail = `organizer-${suffix}@example.test`;
  const organizerPassword = `Organizer-${suffix}-Password!`;
  const adminAccount = await signUp(adminEmail, adminPassword);

  const unauthorized = await callFunction(
    "createManagedUser",
    adminAccount.idToken,
    {
      name: "Unauthorized Organizer",
      email: `unauthorized-${suffix}@example.test`,
      phone: "",
      password: organizerPassword,
      role: "organizer",
    },
  );
  assert.equal(unauthorized.body.error?.status, "PERMISSION_DENIED");

  const rejected = await callFunction(
    "bootstrapFirstAdmin",
    adminAccount.idToken,
    { bootstrapSecret: "wrong-local-test-key" },
  );
  assert.equal(rejected.body.error?.status, "PERMISSION_DENIED");

  const bootstrap = await callFunction(
    "bootstrapFirstAdmin",
    adminAccount.idToken,
    { bootstrapSecret: "" },
  );
  assert.equal(bootstrap.response.status, 200, JSON.stringify(bootstrap.body));
  assert.equal(bootstrap.body.result?.role, "admin");

  const duplicate = await callFunction(
    "bootstrapFirstAdmin",
    adminAccount.idToken,
    { bootstrapSecret: "" },
  );
  assert.equal(duplicate.body.error?.status, "FAILED_PRECONDITION");

  const adminSignIn = await postJson(
    `${authBase}/accounts:signInWithPassword?key=fake-api-key`,
    { email: adminEmail, password: adminPassword, returnSecureToken: true },
  );
  assert.equal(adminSignIn.response.status, 200, JSON.stringify(adminSignIn.body));
  assert.equal(tokenClaims(adminSignIn.body.idToken).role, "admin");

  const created = await callFunction(
    "createManagedUser",
    adminSignIn.body.idToken,
    {
      name: "Local Emulator Organizer",
      email: organizerEmail,
      phone: "",
      password: organizerPassword,
      role: "organizer",
    },
  );
  assert.equal(created.response.status, 200, JSON.stringify(created.body));
  assert.equal(created.body.result?.role, "organizer");

  const organizerSignIn = await postJson(
    `${authBase}/accounts:signInWithPassword?key=fake-api-key`,
    { email: organizerEmail, password: organizerPassword, returnSecureToken: true },
  );
  assert.equal(organizerSignIn.response.status, 200,
    JSON.stringify(organizerSignIn.body));
  assert.equal(tokenClaims(organizerSignIn.body.idToken).role, "organizer");

  const profileResponse = await fetch(
    `${firestoreBase}/users/${created.body.result.uid}`,
    { headers: { Authorization: `Bearer ${organizerSignIn.body.idToken}` } },
  );
  let profile = await profileResponse.json();
  assert.equal(profileResponse.status, 200, JSON.stringify(profile));
  assert.equal(profile.fields.role.stringValue, "organizer");
  assert.equal(profile.fields.active.booleanValue, true);

  const updateMask = new URLSearchParams();
  updateMask.append("updateMask.fieldPaths", "name");
  updateMask.append("updateMask.fieldPaths", "updatedAt");
  const profileUpdate = await fetch(
    `${firestoreBase}/users/${created.body.result.uid}?${updateMask}`,
    {
      method: "PATCH",
      headers: {
        Authorization: `Bearer ${organizerSignIn.body.idToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        fields: {
          name: { stringValue: "Updated Local Organizer" },
          updatedAt: { timestampValue: new Date().toISOString() },
        },
      }),
    },
  );
  const updatedProfile = await profileUpdate.json();
  assert.equal(profileUpdate.status, 200, JSON.stringify(updatedProfile));
  profile = updatedProfile;
  assert.equal(profile.fields.name.stringValue, "Updated Local Organizer");
  assert.equal(profile.fields.role.stringValue, "organizer");
  assert.equal(profile.fields.active.booleanValue, true);
  console.log("Admin bootstrap and managed organizer account passed in emulators.");
}

main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
