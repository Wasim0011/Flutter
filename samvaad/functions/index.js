const { onTaskDispatched } = require("firebase-functions/v2/tasks");
const { getFunctions } = require("firebase-admin/functions");
const admin = require("firebase-admin");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const {
  onDocumentCreated,
  onDocumentWritten,
} = require("firebase-functions/v2/firestore");
const { AccessToken } = require("livekit-server-sdk");

if (!admin.apps.length) {
  admin.initializeApp();
}

async function collectTokensForUsers(db, userIds) {
  const docs = await Promise.all(
    userIds.map((uid) => db.collection("users").doc(uid).get())
  );
  const tokenToUserIds = new Map();
  for (const doc of docs) {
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
  return tokenToUserIds;
}

async function cleanupStaleTokens(db, tokens, tokenToUserIds, response) {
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

    const db = admin.firestore();
    const callSnap = await db.collection("calls").doc(roomName).get();
    if (!callSnap.exists) {
      throw new HttpsError("not-found", "Call not found.");
    }
    const callData = callSnap.data() || {};
    const participantIds = Array.isArray(callData.participantIds)
      ? callData.participantIds
      : [];
    if (!participantIds.includes(request.auth.uid)) {
      throw new HttpsError(
        "permission-denied",
        "You are not a participant in this call."
      );
    }
    if (callData.status !== "ringing" && callData.status !== "active") {
      throw new HttpsError(
        "failed-precondition",
        "This call is no longer active."
      );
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
    if (!messageData || messageData.type === "call") return;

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

    let previewText = rawText;
    if (!previewText) {
      if (messageData.type === "image") {
        previewText = "📷 Photo";
      } else if (messageData.type === "audio") {
        previewText = "🎤 Voice message";
      } else {
        previewText = "Sent a message";
      }
    }
    const notificationTitle = isGroup ? groupTitle : senderName;
    const notificationBody = isGroup ? `${senderName}: ${previewText}` : previewText;
    const chatTitleForTap = isGroup ? groupTitle : senderName;

    const tokenToUserIds = await collectTokensForUsers(db, recipientIds);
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

    await cleanupStaleTokens(db, tokens, tokenToUserIds, response);
  }
);

exports.expireRingingCall = onTaskDispatched(
  {
    region: "us-central1",
    retryConfig: {
      maxAttempts: 3,
      minBackoffSeconds: 10,
    },
    rateLimits: {
      maxConcurrentDispatches: 10,
    },
  },
  async (req) => {
    const callId = req.data && req.data.callId;
    if (!callId || typeof callId !== "string") return;

    const db = admin.firestore();
    const docRef = db.collection("calls").doc(callId);
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(docRef);
      if (!snap.exists) return;
      const data = snap.data() || {};
      if (data.status !== "ringing") return;
      tx.update(docRef, {
        status: "missed",
        endedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
    });
  }
);

exports.handleCallWrite = onDocumentWritten(
  "calls/{callId}",
  async (event) => {
    const beforeData = event.data && event.data.before ? event.data.before.data() : null;
    const afterData = event.data && event.data.after ? event.data.after.data() : null;
    if (!afterData) return;

    const prevStatus = beforeData ? beforeData.status : null;
    const status = afterData.status;
    if (prevStatus === status) return;

    const { callId } = event.params;
    const callerId = typeof afterData.callerId === "string" ? afterData.callerId : "";
    if (!callerId) return;

    const roomName =
      typeof afterData.roomName === "string" && afterData.roomName.trim()
        ? afterData.roomName.trim()
        : callId;
    const callType = afterData.callType === "voice" ? "voice" : "video";
    const conversationId =
      typeof afterData.conversationId === "string" ? afterData.conversationId.trim() : "";
    const participantIds = Array.isArray(afterData.participantIds)
      ? afterData.participantIds
      : [];
    const calleeIds = participantIds.filter((uid) => uid !== callerId);
    const durationSeconds =
      typeof afterData.durationSeconds === "number" ? afterData.durationSeconds : 0;

    const db = admin.firestore();
    const callerSnap = await db.collection("users").doc(callerId).get();
    const callerData = callerSnap.exists ? callerSnap.data() || {} : {};
    const callerName =
      typeof callerData.displayName === "string" && callerData.displayName.trim()
        ? callerData.displayName.trim()
        : "Samvaad user";

    // 1. Incoming call push (data-only on Android so background handler rings)
        //    + 45s server-side stale-ring expiry task.
        if (status === "ringing") {
          try {
            await getFunctions()
              .taskQueue("locations/us-central1/functions/expireRingingCall")
              .enqueue({ callId }, { scheduleDelaySeconds: 45 });
          } catch (err) {
            console.error("Failed to enqueue expireRingingCall:", err);
          }

          if (calleeIds.length > 0) {
            try {
              const tokenToUserIds = await collectTokensForUsers(db, calleeIds);
              const tokens = Array.from(tokenToUserIds.keys());
              if (tokens.length > 0) {
                const response = await admin.messaging().sendEachForMulticast({
                  tokens,
                  data: {
                    type: "incoming_call",
                    callId,
                    roomName,
                    callerId,
                    callerName,
                    callType,
                    conversationId,
                    participantIds: JSON.stringify(participantIds),
                  },
                  android: {
                    priority: "high",
                    ttl: 45000,
                  },
                  apns: {
                    headers: {
                      "apns-priority": "10",
                      "apns-expiration": String(Math.floor(Date.now() / 1000) + 45),
                    },
                    payload: {
                      aps: {
                        alert: {
                          title: callerName,
                          body:
                            callType === "voice"
                              ? "Incoming voice call"
                              : "Incoming video call",
                        },
                        sound: "default",
                      },
                    },
                  },
                });
                await cleanupStaleTokens(db, tokens, tokenToUserIds, response);
              }
            } catch (err) {
              console.error("incoming_call push failed:", err);
            }
          }
        }

    // 2. Dismiss ringing notification when call leaves ringing state.
    if (prevStatus === "ringing" && status !== "ringing" && calleeIds.length > 0) {
      try {
        const tokenToUserIds = await collectTokensForUsers(db, calleeIds);
        const tokens = Array.from(tokenToUserIds.keys());
        if (tokens.length > 0) {
          const response = await admin.messaging().sendEachForMulticast({
            tokens,
            data: {
              type: "call_cancel",
              callId,
              status: String(status),
              callerName,
              callType,
              conversationId,
            },
            android: {
              priority: "high",
              ttl: 45000,
            },
          });
          await cleanupStaleTokens(db, tokens, tokenToUserIds, response);
        }
      } catch (err) {
        console.error("call_cancel push failed:", err);
      }
    }

    // 3. Write deterministic call history message in chat (Milestone 3).
    const terminalStatuses = ["ended", "declined", "missed", "cancelled"];
    if (terminalStatuses.includes(status) && conversationId) {
      try {
        const convRef = db.collection("conversations").doc(conversationId);
        const messageRef = convRef.collection("messages").doc(`call_${callId}`);
        const existing = await messageRef.get();
        if (existing.exists) return;

        const kindLabel = callType === "voice" ? "voice call" : "video call";
        const previewText =
          status === "missed"
            ? `Missed ${kindLabel}`
            : status === "declined"
              ? `Declined ${kindLabel}`
              : status === "cancelled"
                ? `Cancelled ${kindLabel}`
                : callType === "voice"
                  ? "Voice call"
                  : "Video call";
        const iconPrefix = callType === "voice" ? "📞" : "📹";

        await messageRef.set({
          senderId: callerId,
          text: previewText,
          sentAt: afterData.createdAt || admin.firestore.FieldValue.serverTimestamp(),
          type: "call",
          callId,
          callType,
          callStatus: status,
          callDurationSeconds: status === "ended" ? durationSeconds : 0,
          deliveredTo: [],
          readBy: [],
          reactions: {},
          deletedFor: [],
          deletedForEveryone: false,
        });

        const convSnap = await convRef.get();
        if (convSnap.exists) {
          const updateData = {
            lastMessagePreview: `${iconPrefix} ${previewText}`,
            lastMessageAt:
              afterData.endedAt || admin.firestore.FieldValue.serverTimestamp(),
            hiddenFor: [],
          };
          if (status === "missed") {
            for (const uid of calleeIds) {
              updateData[`unreadCounts.${uid}`] = admin.firestore.FieldValue.increment(1);
            }
          }
          await convRef.update(updateData);
        }
      } catch (err) {
        console.error("call history write failed:", err);
      }
    }
  }
);