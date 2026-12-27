const admin = require("firebase-admin");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const { AccessToken } = require("livekit-server-sdk");

if (!admin.apps.length) {
  admin.initializeApp();
}

exports.generateLiveKitToken = onCall(
  {
      invoker: "public",
      secrets: ["LIVEKIT_API_KEY", "LIVEKIT_API_SECRET"],
    },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Must be signed in.");
    }

    const apiKey = process.env.LIVEKIT_API_KEY;
    const apiSecret = process.env.LIVEKIT_API_SECRET;
    if (!apiKey || !apiSecret) {
      throw new HttpsError(
        "failed-precondition",
        "LiveKit credentials are not configured."
      );
    }

    const rawRoomName = request.data && request.data.roomName;
    const roomName = typeof rawRoomName === "string" ? rawRoomName.trim() : "";
    if (!roomName) {
      throw new HttpsError("invalid-argument", "roomName is required.");
    }

    const token = new AccessToken(apiKey, apiSecret, {
      identity: request.auth.uid,
    });
    token.addGrant({
      roomJoin: true,
      room: roomName,
      canPublish: true,
      canSubscribe: true,
      canPublishData: true,
    });

    return { token: await token.toJwt() };
  }
);

exports.sendMessageNotification = onDocumentCreated(
  "conversations/{conversationId}/messages/{messageId}",
  async (event) => {
    const messageData = event.data ? event.data.data() : null;
    if (!messageData) return;

    const { conversationId } = event.params;
    const senderId = messageData.senderId;
    const rawText = typeof messageData.text === "string" ? messageData.text.trim() : "";
    if (!senderId) return;

    const db = admin.firestore();
    const convSnap = await db.collection("conversations").doc(conversationId).get();
    if (!convSnap.exists) return;

    const convData = convSnap.data() || {};
    const participantIds = Array.isArray(convData.participantIds)
      ? convData.participantIds
      : [];
    const recipientIds = participantIds.filter((uid) => uid !== senderId);
    if (recipientIds.length === 0) return;

    const senderSnap = await db.collection("users").doc(senderId).get();
    const senderData = senderSnap.exists ? senderSnap.data() || {} : {};
    const senderName =
      typeof senderData.displayName === "string" && senderData.displayName.trim()
        ? senderData.displayName.trim()
        : "New message";

    const isGroup = convData.type === "group";
    const groupTitle =
      typeof convData.title === "string" && convData.title.trim()
        ? convData.title.trim()
        : "Group";

    const previewText = rawText || "Sent a message";
    const notificationTitle = isGroup ? groupTitle : senderName;
    const notificationBody = isGroup ? `${senderName}: ${previewText}` : previewText;
    const chatTitleForTap = isGroup ? groupTitle : senderName;

    const recipientDocs = await Promise.all(
      recipientIds.map((uid) => db.collection("users").doc(uid).get())
    );

    const tokenToUserIds = new Map();
    for (const doc of recipientDocs) {
      if (!doc.exists) continue;
      const tokens = Array.isArray(doc.data().fcmTokens) ? doc.data().fcmTokens : [];
      for (const token of tokens) {
        if (typeof token === "string" && token.length > 0) {
          const owners = tokenToUserIds.get(token) || [];
          owners.push(doc.id);
          tokenToUserIds.set(token, owners);
        }
      }
    }

    const tokens = Array.from(tokenToUserIds.keys());
    if (tokens.length === 0) return;

    const response = await admin.messaging().sendEachForMulticast({
      tokens,
      notification: {
        title: notificationTitle,
        body: notificationBody,
      },
      data: {
        conversationId,
        title: chatTitleForTap,
        senderId,
      },
      android: {
        priority: "high",
        ttl: 2419200000, // 28 days offline queue retention
        notification: {
          channelId: "samvaad_messages",
          sound: "default",
          tag: conversationId,
        },
      },
      apns: {
        headers: {
          "apns-priority": "10",
        },
        payload: {
          aps: {
            sound: "default",
          },
        },
      },
    });

    // Clean up stale or unregistered device tokens automatically.
    const staleTokensByUser = new Map();
    response.responses.forEach((res, idx) => {
      if (!res.success && res.error) {
        const code = res.error.code;
        if (
          code === "messaging/registration-token-not-registered" ||
          code === "messaging/invalid-registration-token"
        ) {
          const badToken = tokens[idx];
          const owners = tokenToUserIds.get(badToken) || [];
          for (const uid of owners) {
            const list = staleTokensByUser.get(uid) || [];
            list.push(badToken);
            staleTokensByUser.set(uid, list);
          }
        }
      }
    });

    await Promise.all(
      Array.from(staleTokensByUser.entries()).map(([uid, badTokens]) =>
        db
          .collection("users")
          .doc(uid)
          .update({
            fcmTokens: admin.firestore.FieldValue.arrayRemove(...badTokens),
          })
      )
    );
  }
);