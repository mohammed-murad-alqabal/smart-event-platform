const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { defineSecret } = require("firebase-functions/params");
const { FieldValue, Timestamp } = require("firebase-admin/firestore");
const admin = require("firebase-admin");
const crypto = require("node:crypto");
const {
  allowsSecretlessBootstrap,
  matchesAdminBootstrapSecret,
} = require("./admin_bootstrap_secret");

admin.initializeApp();

const qrSecret = defineSecret("QR_SIGNING_SECRET");
const adminBootstrapSecret = defineSecret("ADMIN_BOOTSTRAP_SECRET");
const REGION = "me-central2";

function requireAuth(request) {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.");
  }
  return request.auth;
}

function roleFrom(request) {
  return request.auth?.token?.role || null;
}

async function setRoleClaim(uid, role) {
  const account = await admin.auth().getUser(uid);
  await admin.auth().setCustomUserClaims(uid, {
    ...account.customClaims,
    role,
  });
}

function signPayload(payload, secret) {
  const encoded = Buffer.from(JSON.stringify(payload), "utf8").toString("base64url");
  const signature = crypto.createHmac("sha256", secret)
    .update(encoded)
    .digest("base64url");
  return `${encoded}.${signature}`;
}

function verifySignedPayload(qrValue, secret) {
  let raw = String(qrValue || "").trim();
  if (raw.startsWith("smart-event://")) {
    try {
      raw = new URL(raw).searchParams.get("nonce") || raw;
    } catch (_) {
      throw new HttpsError("invalid-argument", "رمز QR غير صالح.");
    }
  }
  const parts = raw.split(".");
  if (parts.length !== 2) throw new HttpsError("invalid-argument", "رمز QR غير صالح.");
  const [encoded, signature] = parts;
  let payload;
  try {
    payload = JSON.parse(Buffer.from(encoded, "base64url").toString("utf8"));
  } catch (_) {
    throw new HttpsError("invalid-argument", "رمز QR غير صالح.");
  }
  const expected = crypto.createHmac("sha256", secret)
    .update(encoded)
    .digest("base64url");
  const supplied = Buffer.from(signature);
  const calculated = Buffer.from(expected);
  if (supplied.length !== calculated.length ||
      !crypto.timingSafeEqual(supplied, calculated)) {
    throw new HttpsError("permission-denied", "رمز QR غير موقّع أو تم تعديله.");
  }
  if (!payload.v || !payload.uid || !payload.eventId ||
      !payload.ticketId || !payload.nonce || !payload.exp) {
    throw new HttpsError("invalid-argument", "بيانات رمز QR ناقصة.");
  }
  if (Number(payload.exp) <= Date.now()) {
    throw new HttpsError("failed-precondition", "انتهت صلاحية التذكرة.");
  }
  return payload;
}

exports.bootstrapFirstAdmin = onCall(
  { region: REGION, secrets: [adminBootstrapSecret] },
  async (request) => {
    requireAuth(request);
    const rawBootstrapSecret = request.data?.bootstrapSecret;
    const suppliedSecret =
      typeof rawBootstrapSecret === "string" ? rawBootstrapSecret : "";
    const localEmulatorWithoutSecret = allowsSecretlessBootstrap(
      rawBootstrapSecret,
      process.env.FUNCTIONS_EMULATOR === "true",
    );
    if (!localEmulatorWithoutSecret &&
        !matchesAdminBootstrapSecret(
          suppliedSecret,
          adminBootstrapSecret.value(),
        )) {
      throw new HttpsError("permission-denied",
        "رمز إعداد المدير الأول غير صالح.");
    }

    const db = admin.firestore();
    const uid = request.auth.uid;
    const bootstrapRef = db.collection("system").doc("adminBootstrap");
    await db.runTransaction(async (transaction) => {
      const bootstrapSnapshot = await transaction.get(bootstrapRef);
      const adminSnapshot = await transaction.get(
        db.collection("users").where("role", "==", "admin").limit(1),
      );
      if (bootstrapSnapshot.exists || !adminSnapshot.empty) {
        throw new HttpsError("failed-precondition",
          "تم إعداد مدير بالفعل؛ استخدم حساب مدير معتمد.");
      }
      transaction.create(bootstrapRef, {
        uid,
        createdAt: FieldValue.serverTimestamp(),
      });
    });

    try {
      await setRoleClaim(uid, "admin");
      await db.collection("users").doc(uid).set({
        role: "admin",
        active: true,
        updatedAt: FieldValue.serverTimestamp(),
      }, { merge: true });
    } catch (error) {
      await db.runTransaction(async (transaction) => {
        const [bootstrapSnapshot, profileSnapshot] = await Promise.all([
          transaction.get(bootstrapRef),
          transaction.get(db.collection("users").doc(uid)),
        ]);
        if (bootstrapSnapshot.data()?.uid === uid &&
            (!profileSnapshot.exists ||
             profileSnapshot.data()?.role !== "admin")) {
          transaction.delete(bootstrapRef);
        }
      });
      throw new HttpsError("internal", "تعذر إكمال تهيئة المدير الأول.");
    }
    return { uid, role: "admin" };
  },
);

async function requireAdmin(request) {
  requireAuth(request);
  const profile = await admin.firestore()
    .collection("users")
    .doc(request.auth.uid)
    .get();
  if (!profile.exists || profile.data()?.active === false ||
      profile.data()?.role !== "admin") {
    throw new HttpsError("permission-denied", "هذه العملية متاحة للمدير فقط.");
  }
  if (roleFrom(request) !== "admin") {
    await setRoleClaim(request.auth.uid, "admin");
  }
}

async function requireOrganizerOrAdmin(request) {
  const auth = requireAuth(request);
  const profile = await admin.firestore()
    .collection("users")
    .doc(auth.uid)
    .get();
  const role = profile.data()?.role;
  if (!profile.exists || profile.data()?.active === false ||
      (role !== "organizer" && role !== "admin")) {
    throw new HttpsError("permission-denied",
      "يلزم دور منظم أو مدير لتسجيل الحضور.");
  }
  if (roleFrom(request) !== role) {
    await setRoleClaim(auth.uid, role);
  }
  return role;
}

exports.createManagedUser = onCall(
  { region: REGION, secrets: [] },
  async (request) => {
    await requireAdmin(request);
    const name = String(request.data?.name || "").trim();
    const email = String(request.data?.email || "").trim().toLowerCase();
    const phone = String(request.data?.phone || "").trim();
    const password = String(request.data?.password || "");
    const role = String(request.data?.role || "").trim();
    if (name.length < 2) {
      throw new HttpsError("invalid-argument", "الاسم الكامل مطلوب.");
    }
    if (!email || !/^[^@]+@[^@]+\.[^@]+$/.test(email)) {
      throw new HttpsError("invalid-argument", "البريد الإلكتروني غير صالح.");
    }
    if (password.length < 8) {
      throw new HttpsError("invalid-argument", "كلمة المرور من 8 أحرف على الأقل.");
    }
    if (!["participant", "organizer", "admin"].includes(role)) {
      throw new HttpsError("invalid-argument", "الدور المحدد غير صالح.");
    }
    let account;
    try {
      const createOptions = {
        email,
        password,
        displayName: name,
      };
      if (phone.startsWith("+")) createOptions.phoneNumber = phone;
      account = await admin.auth().createUser(createOptions);
    } catch (error) {
      if (error?.code === "auth/email-already-exists") {
        throw new HttpsError("already-exists", "البريد الإلكتروني مستخدم مسبقاً.");
      }
      throw new HttpsError("internal", "تعذر إنشاء الحساب السحابي.");
    }
    try {
      await setRoleClaim(account.uid, role);
      await admin.firestore().collection("users").doc(account.uid).set({
        name,
        email,
        phone,
        role,
        active: true,
        createdAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
        createdBy: request.auth.uid,
      });
    } catch (error) {
      await admin.auth().deleteUser(account.uid);
      throw new HttpsError("internal", "تعذر حفظ ملف الحساب السحابي.");
    }
    return { uid: account.uid, name, email, phone, role };
  },
);

exports.deleteManagedUser = onCall(
  { region: REGION, secrets: [] },
  async (request) => {
    await requireAdmin(request);
    const uid = String(request.data?.uid || "").trim();
    if (!uid) {
      throw new HttpsError("invalid-argument", "معرّف المستخدم مطلوب.");
    }
    if (uid === request.auth.uid) {
      throw new HttpsError("failed-precondition", "لا يمكنك عزل حسابك الحالي.");
    }
    const profile = await admin.firestore().collection("users").doc(uid).get();
    if (!profile.exists) {
      throw new HttpsError("not-found", "المستخدم غير موجود.");
    }
    if (profile.data()?.role === "admin") {
      const admins = await admin.firestore()
        .collection("users")
        .where("role", "==", "admin")
        .limit(2)
        .get();
      if (admins.size <= 1) {
        throw new HttpsError("failed-precondition",
          "يجب الإبقاء على مدير واحد على الأقل.");
      }
    }
    await admin.auth().updateUser(uid, { disabled: true });
    await admin.firestore().collection("users").doc(uid).set({
      active: false,
      disabledAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true });
    return { uid, active: false };
  },
);

exports.setUserRole = onCall(
  { region: REGION, secrets: [] },
  async (request) => {
    await requireAdmin(request);
    const targetUid = String(request.data?.uid || "").trim();
    const role = String(request.data?.role || "").trim();
    if (!["participant", "organizer", "admin"].includes(role)) {
      throw new HttpsError("invalid-argument", "الدور المحدد غير صالح.");
    }
    if (!targetUid) {
      throw new HttpsError("invalid-argument", "معرّف المستخدم مطلوب.");
    }
    await setRoleClaim(targetUid, role);
    await admin.firestore().collection("users").doc(targetUid).set({
      role,
      updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true });
    return { uid: targetUid, role };
  },
);

exports.registerForEvent = onCall(
  { region: REGION, secrets: [qrSecret] },
  async (request) => {
    const auth = requireAuth(request);
    const eventId = String(request.data?.eventId || "").trim();
    if (!eventId) {
      throw new HttpsError("invalid-argument", "معرّف الفعالية مطلوب.");
    }
    const uid = auth.uid;
    const db = admin.firestore();
    return db.runTransaction(async (transaction) => {
      const eventRef = db.collection("public_events").doc(eventId);
      const eventSnap = await transaction.get(eventRef);
      if (!eventSnap.exists) {
        throw new HttpsError("not-found", "الفعالية غير موجودة.");
      }
      const event = eventSnap.data();
      if (!event.isPublished || event.status !== "active") {
        throw new HttpsError("failed-precondition", "الفعالية غير متاحة للتسجيل.");
      }
      const now = Date.now();
      const startsAt = event.startsAt?.toMillis?.() || Number.POSITIVE_INFINITY;
      const closesAt = event.registrationClosesAt?.toMillis?.();
      if (closesAt && now >= closesAt) {
        throw new HttpsError("failed-precondition", "أُغلق التسجيل لهذه الفعالية.");
      }
      if (now >= startsAt) {
        throw new HttpsError("failed-precondition", "بدأت الفعالية ولم يعد التسجيل متاحاً.");
      }
      const registrationRef = eventRef.collection("registrations").doc(uid);
      const existing = await transaction.get(registrationRef);
      if (existing.exists && existing.data()?.status === "registered") {
        throw new HttpsError("already-exists", "سبق تسجيل هذا المستخدم في الفعالية.");
      }
      const capacity = Number(event.capacity || 0);
      const registeredCount = Number(event.registeredCount || 0);
      if (capacity <= 0 || registeredCount >= capacity) {
        throw new HttpsError("resource-exhausted", "اكتملت سعة الفعالية.");
      }
      const nonce = crypto.randomBytes(32).toString("base64url");
      const ticketId = `ticket-${eventId}-${uid}`;
      const eventEnd = event.endsAt?.toMillis?.() || now + 24 * 60 * 60 * 1000;
      const payload = {
        v: 1,
        uid,
        eventId,
        ticketId,
        nonce,
        exp: eventEnd,
      };
      const qrValue = signPayload(payload, qrSecret.value());
      const issuedAt = Timestamp.now();
      transaction.set(registrationRef, {
        uid,
        eventId,
        status: "registered",
        createdAt: issuedAt,
        updatedAt: issuedAt,
      });
      transaction.set(db.collection("accounts").doc(uid)
        .collection("registrations").doc(ticketId), {
        uid,
        eventId,
        ticketId,
        status: "registered",
        createdAt: issuedAt,
        updatedAt: issuedAt,
      });
      transaction.set(db.collection("accounts").doc(uid)
        .collection("tickets").doc(ticketId), {
        id: ticketId,
        uid,
        eventId,
        nonce,
        qrValue,
        status: "issued",
        issuedAt,
        expiresAt: Timestamp.fromMillis(eventEnd),
      });
      transaction.update(eventRef, {
        registeredCount: registeredCount + 1,
        updatedAt: FieldValue.serverTimestamp(),
      });
      return {
        eventId,
        ticketId,
        nonce,
        qrValue,
      };
    });
  },
);

exports.cancelEventRegistration = onCall(
  { region: REGION },
  async (request) => {
    const auth = requireAuth(request);
    const eventId = String(request.data?.eventId || "").trim();
    if (!eventId) {
      throw new HttpsError("invalid-argument", "معرّف الفعالية مطلوب.");
    }
    const uid = auth.uid;
    const db = admin.firestore();
    return db.runTransaction(async (transaction) => {
      const eventRef = db.collection("public_events").doc(eventId);
      const eventSnap = await transaction.get(eventRef);
      if (!eventSnap.exists) {
        throw new HttpsError("not-found", "الفعالية غير موجودة.");
      }
      const registrationRef = eventRef.collection("registrations").doc(uid);
      const registrationSnap = await transaction.get(registrationRef);
      if (!registrationSnap.exists ||
          registrationSnap.data()?.status === "cancelled") {
        throw new HttpsError("not-found", "لا يوجد تسجيل لإلغائه.");
      }
      const attendanceSnapshot = await db.collection("accounts").doc(uid)
        .collection("attendance")
        .where("eventId", "==", eventId)
        .limit(1)
        .get();
      if (!attendanceSnapshot.empty) {
        throw new HttpsError("failed-precondition",
          "لا يمكن إلغاء تسجيل تم استخدامه للحضور.");
      }
      const registeredCount = Number(eventSnap.data().registeredCount || 0);
      const ticketId = `ticket-${eventId}-${uid}`;
      transaction.update(registrationRef, {
        status: "cancelled",
        updatedAt: FieldValue.serverTimestamp(),
      });
      transaction.update(db.collection("accounts").doc(uid)
        .collection("tickets").doc(ticketId), {
        status: "cancelled",
        updatedAt: FieldValue.serverTimestamp(),
      });
      transaction.update(eventRef, {
        registeredCount: Math.max(0, registeredCount - 1),
        updatedAt: FieldValue.serverTimestamp(),
      });
      return { eventId, ticketId, status: "cancelled" };
    });
  },
);

exports.previewCheckIn = onCall(
  { region: REGION, secrets: [qrSecret] },
  async (request) => {
    const auth = requireAuth(request);
    const role = await requireOrganizerOrAdmin(request);
    const qrValue = String(request.data?.qrValue || "").trim();
    const sessionId = String(request.data?.sessionId || "").trim();
    if (!qrValue || !sessionId) {
      throw new HttpsError("invalid-argument", "رمز QR والجلسة مطلوبان.");
    }
    const payload = verifySignedPayload(qrValue, qrSecret.value());
    const db = admin.firestore();
    const sessionSnap = await db.collection("public_sessions").doc(sessionId).get();
    if (!sessionSnap.exists) {
      throw new HttpsError("not-found", "الجلسة غير موجودة.");
    }
    const session = sessionSnap.data();
    if (session.eventId !== payload.eventId) {
      throw new HttpsError("failed-precondition", "التذكرة لا تخص هذه الجلسة.");
    }
    const eventRef = db.collection("public_events").doc(payload.eventId);
    const eventSnap = await eventRef.get();
    if (!eventSnap.exists) {
      throw new HttpsError("not-found", "الفعالية غير موجودة.");
    }
    const event = eventSnap.data();
    if (role !== "admin" && event.organizerId !== auth.uid) {
      throw new HttpsError("permission-denied",
        "لا تملك صلاحية تسجيل حضور لهذه الفعالية.");
    }
    const ticketRef = db.collection("accounts").doc(payload.uid)
      .collection("tickets").doc(payload.ticketId);
    const ticketSnap = await ticketRef.get();
    if (!ticketSnap.exists) {
      throw new HttpsError("not-found", "التذكرة غير موجودة.");
    }
    const ticket = ticketSnap.data();
    if (ticket.status !== "issued" ||
        ticket.eventId !== payload.eventId ||
        ticket.uid !== payload.uid ||
        ticket.nonce !== payload.nonce) {
      throw new HttpsError("failed-precondition",
        "التذكرة ملغاة أو منتهية أو غير مطابقة.");
    }
    const attendanceSnap = await db.collection("accounts").doc(payload.uid)
      .collection("attendance")
      .doc(`${payload.ticketId}-${sessionId}`)
      .get();
    if (attendanceSnap.exists) {
      throw new HttpsError("already-exists",
        "تم تسجيل هذه التذكرة للحضور في الجلسة مسبقاً.");
    }
    const participantSnap = await db.collection("users").doc(payload.uid).get();
    return {
      userName: participantSnap.data()?.name || "مشارك",
      eventId: payload.eventId,
      eventTitle: event.title || "",
      sessionTitle: session.title || "",
      ticketId: payload.ticketId,
    };
  },
);

exports.verifyCheckIn = onCall(
  { region: REGION, secrets: [qrSecret] },
  async (request) => {
    const auth = requireAuth(request);
    const role = await requireOrganizerOrAdmin(request);
    const qrValue = String(request.data?.qrValue || "").trim();
    const sessionId = String(request.data?.sessionId || "").trim();
    if (!qrValue || !sessionId) {
      throw new HttpsError("invalid-argument", "رمز QR والجلسة مطلوبان.");
    }
    const payload = verifySignedPayload(qrValue, qrSecret.value());
    const db = admin.firestore();
    return db.runTransaction(async (transaction) => {
      const sessionRef = db.collection("public_sessions").doc(sessionId);
      const sessionSnap = await transaction.get(sessionRef);
      if (!sessionSnap.exists) {
        throw new HttpsError("not-found", "الجلسة غير موجودة.");
      }
      const session = sessionSnap.data();
      if (session.eventId !== payload.eventId) {
        throw new HttpsError("failed-precondition", "التذكرة لا تخص هذه الجلسة.");
      }
      const eventRef = db.collection("public_events").doc(payload.eventId);
      const eventSnap = await transaction.get(eventRef);
      if (!eventSnap.exists) {
        throw new HttpsError("not-found", "الفعالية غير موجودة.");
      }
      const event = eventSnap.data();
      if (role !== "admin" && event.organizerId !== auth.uid) {
        throw new HttpsError("permission-denied",
          "لا تملك صلاحية تسجيل حضور لهذه الفعالية.");
      }
      const startsAt = session.startsAt?.toMillis?.();
      const endsAt = session.endsAt?.toMillis?.();
      const now = Date.now();
      if (!startsAt || !endsAt || now < startsAt || now > endsAt) {
        throw new HttpsError("failed-precondition",
          "لا يمكن تسجيل الحضور خارج نافذة الجلسة.");
      }
      const ticketRef = db.collection("accounts").doc(payload.uid)
        .collection("tickets").doc(payload.ticketId);
      const ticketSnap = await transaction.get(ticketRef);
      if (!ticketSnap.exists) {
        throw new HttpsError("not-found", "التذكرة غير موجودة.");
      }
      const ticket = ticketSnap.data();
      if (ticket.status !== "issued" ||
          ticket.eventId !== payload.eventId ||
          ticket.uid !== payload.uid ||
          ticket.nonce !== payload.nonce) {
        throw new HttpsError("failed-precondition",
          "التذكرة ملغاة أو منتهية أو غير مطابقة.");
      }
      const attendanceRef = db.collection("accounts").doc(payload.uid)
        .collection("attendance").doc(`${payload.ticketId}-${sessionId}`);
      const attendanceSnap = await transaction.get(attendanceRef);
      if (attendanceSnap.exists) {
        throw new HttpsError("already-exists",
          "تم تسجيل هذه التذكرة للحضور في الجلسة مسبقاً.");
      }
      const checkedAt = Timestamp.now();
      transaction.set(attendanceRef, {
        ticketId: payload.ticketId,
        uid: payload.uid,
        eventId: payload.eventId,
        sessionId,
        checkedInAt: checkedAt,
        checkedInBy: auth.uid,
      });
      transaction.set(db.collection("public_attendance").doc(
        `${payload.eventId}-${sessionId}-${payload.uid}`
      ), {
        eventId: payload.eventId,
        sessionId,
        uid: payload.uid,
        ticketId: payload.ticketId,
        checkedInAt: checkedAt,
      });
      return {
        uid: payload.uid,
        eventId: payload.eventId,
        sessionId,
        ticketId: payload.ticketId,
        checkedInAt: checkedAt.toMillis(),
      };
    });
  },
);
