const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");

initializeApp();

/**
 * VELORA — SMA Negeri 2 Tondano
 * Worker FCM otomatis yang memproses dokumen baru pada koleksi `fcm_queue`
 * dan mengirimkan push notification real-time baik ke FCM topic maupun
 * token perangkat pengguna (`users/{targetUserId}.fcmTokens`).
 */
exports.dispatchFcmQueue = onDocumentCreated(
  {
    document: "fcm_queue/{docId}",
    region: "asia-southeast2",
  },
  async (event) => {
    const snap = event.data;
    if (!snap) return;

    const payload = snap.data() || {};
    const title = String(payload.title || "Notifikasi VELORA").trim();
    const body = String(payload.body || "").trim();
    const topic = String(payload.topic || "").trim();
    const targetUserId = String(payload.targetUserId || "").trim();
    const channelId = String(
      payload.channelId || "velora_attendance_channel"
    ).trim();

    if (!body) {
      await snap.ref.set(
        {
          status: "skipped",
          reason: "Empty notification body",
          dispatchedAt: FieldValue.serverTimestamp(),
        },
        { merge: true }
      );
      return;
    }

    const rawData = payload.data && typeof payload.data === "object"
      ? payload.data
      : {};
    const stringData = {};
    for (const [k, v] of Object.entries(rawData)) {
      stringData[String(k)] = String(v ?? "");
    }

    const messaging = getMessaging();
    const db = getFirestore();

    const androidConfig = {
      priority: "high",
      notification: {
        channelId,
        sound: "default",
      },
    };

    try {
      // 1. Kirim berdasarkan FCM Topic (contoh: velora_class_xi_a, velora_student_<uid>)
      if (topic) {
        const messageId = await messaging.send({
          topic,
          notification: { title, body },
          data: stringData,
          android: androidConfig,
        });
        await snap.ref.set(
          {
            status: "sent",
            deliveryMode: "topic",
            messageId,
            dispatchedAt: FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
        return;
      }

      // 2. Kirim ke seluruh token FCM terdaftar milik targetUserId
      if (targetUserId) {
        const userSnap = await db.collection("users").doc(targetUserId).get();
        const userData = userSnap.exists ? userSnap.data() || {} : {};
        const tokens = [];
        if (Array.isArray(userData.fcmTokens)) {
          for (const t of userData.fcmTokens) {
            if (typeof t === "string" && t.trim()) tokens.push(t.trim());
          }
        }
        if (
          typeof userData.fcmToken === "string" &&
          userData.fcmToken.trim() &&
          !tokens.includes(userData.fcmToken.trim())
        ) {
          tokens.push(userData.fcmToken.trim());
        }

        if (tokens.length === 0) {
          await snap.ref.set(
            {
              status: "no_tokens",
              dispatchedAt: FieldValue.serverTimestamp(),
            },
            { merge: true }
          );
          return;
        }

        const resp = await messaging.sendEachForMulticast({
          tokens,
          notification: { title, body },
          data: stringData,
          android: androidConfig,
        });

        // Bersihkan token yang sudah tidak terdaftar/kedaluwarsa
        const invalidTokens = [];
        resp.responses.forEach((r, idx) => {
          if (
            !r.success &&
            r.error &&
            (r.error.code === "messaging/registration-token-not-registered" ||
              r.error.code === "messaging/invalid-registration-token")
          ) {
            invalidTokens.push(tokens[idx]);
          }
        });
        if (invalidTokens.length > 0) {
          await db
            .collection("users")
            .doc(targetUserId)
            .set(
              { fcmTokens: FieldValue.arrayRemove(...invalidTokens) },
              { merge: true }
            );
        }

        await snap.ref.set(
          {
            status: resp.successCount > 0 ? "sent" : "failed",
            deliveryMode: "multicast",
            successCount: resp.successCount,
            failureCount: resp.failureCount,
            dispatchedAt: FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
        return;
      }

      await snap.ref.set(
        {
          status: "skipped",
          reason: "No topic or targetUserId specified",
          dispatchedAt: FieldValue.serverTimestamp(),
        },
        { merge: true }
      );
    } catch (err) {
      await snap.ref.set(
        {
          status: "failed",
          error: String(err && err.message ? err.message : err),
          dispatchedAt: FieldValue.serverTimestamp(),
        },
        { merge: true }
      );
    }
  }
);
