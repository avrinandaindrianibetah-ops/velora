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

      // 2. Kirim ke seluruh token FCM terdaftar milik targetUserId (dukung snake_case & camelCase)
      if (targetUserId) {
        const userSnap = await db.collection("users").doc(targetUserId).get();
        const userData = userSnap.exists ? userSnap.data() || {} : {};
        const tokenSet = new Set();
        const arrayFields = [userData.fcm_tokens, userData.fcmTokens];
        for (const arr of arrayFields) {
          if (Array.isArray(arr)) {
            for (const t of arr) {
              if (typeof t === "string" && t.trim()) tokenSet.add(t.trim());
            }
          }
        }
        const singleFields = [userData.fcm_token, userData.fcmToken];
        for (const single of singleFields) {
          if (typeof single === "string" && single.trim()) {
            tokenSet.add(single.trim());
          }
        }
        const tokens = Array.from(tokenSet);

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
          const cleanupUpdate = {
            fcm_tokens: FieldValue.arrayRemove(...invalidTokens),
            fcmTokens: FieldValue.arrayRemove(...invalidTokens),
          };
          if (
            typeof userData.fcm_token === "string" &&
            invalidTokens.includes(userData.fcm_token.trim())
          ) {
            cleanupUpdate.fcm_token = FieldValue.delete();
          }
          if (
            typeof userData.fcmToken === "string" &&
            invalidTokens.includes(userData.fcmToken.trim())
          ) {
            cleanupUpdate.fcmToken = FieldValue.delete();
          }
          await db
            .collection("users")
            .doc(targetUserId)
            .set(cleanupUpdate, { merge: true });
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
