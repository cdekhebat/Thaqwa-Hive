const {initializeApp} = require("firebase-admin/app");
const {FieldValue, getFirestore} = require("firebase-admin/firestore");
const {getMessaging} = require("firebase-admin/messaging");
const {
  onDocumentCreated,
  onDocumentUpdated,
} = require("firebase-functions/v2/firestore");

initializeApp();

const db = getFirestore();
const region = "asia-southeast1";
const appUrl = "https://thaqwahive-17f56.web.app";

async function activeUsers(predicate) {
  const snapshot = await db.collection("users").get();
  return snapshot.docs
    .filter((document) => document.data().active === true)
    .filter((document) => predicate(document.id, document.data()));
}

function managers() {
  return activeUsers((_, user) => ["PM", "Owner"].includes(user.role));
}

function branchSupervisors(branchId) {
  return activeUsers(
    (_, user) => user.role === "SV" && user.branch_id === branchId,
  );
}

function assignedDriver(driverId) {
  return activeUsers(
    (uid, user) => uid === driverId && user.role === "Driver",
  );
}

function uniqueUsers(groups) {
  const users = new Map();
  for (const group of groups) {
    for (const user of group) users.set(user.id, user);
  }
  return [...users.values()];
}

async function sendNotification(users, message) {
  if (users.length === 0) return;
  const batch = db.batch();
  for (const user of users) {
    batch.set(db.collection("notifications").doc(), {
      recipient_uid: user.id,
      title: message.title,
      body: message.body,
      type: message.type,
      order_id: message.orderId,
      read_at: null,
      created_at: FieldValue.serverTimestamp(),
    });
  }
  await batch.commit();

  const registrations = [];
  for (const user of users) {
    const tokenSnapshot = await db
      .collection("device_tokens")
      .where("uid", "==", user.id)
      .where("active", "==", true)
      .get();
    for (const tokenDocument of tokenSnapshot.docs) {
      const token = tokenDocument.data().token;
      if (typeof token === "string" && token.length > 0) {
        registrations.push({reference: tokenDocument.ref, token});
      }
    }
  }
  if (registrations.length === 0) return;

  for (let offset = 0; offset < registrations.length; offset += 500) {
    const chunk = registrations.slice(offset, offset + 500);
    const response = await getMessaging().sendEachForMulticast({
      tokens: chunk.map((registration) => registration.token),
      notification: {title: message.title, body: message.body},
      data: {
        type: message.type,
        order_id: message.orderId,
      },
      android: {
        notification: {channelId: "operations_updates"},
      },
      webpush: {
        fcmOptions: {
          link: `${appUrl}/?order=${encodeURIComponent(message.orderId)}`,
        },
      },
    });
    const cleanup = db.batch();
    let hasCleanup = false;
    response.responses.forEach((result, index) => {
      const code = result.error?.code;
      if (
        code === "messaging/registration-token-not-registered" ||
        code === "messaging/invalid-registration-token"
      ) {
        cleanup.delete(chunk[index].reference);
        hasCleanup = true;
      }
    });
    if (hasCleanup) await cleanup.commit();
  }
}

exports.branchOrderCreated = onDocumentCreated(
  {document: "branch_orders/{orderId}", region},
  async (event) => {
    const order = event.data?.data();
    if (!order || order.demo === true) return;
    await sendNotification(await managers(), {
      title: "New branch order",
      body: `${order.branch_id} submitted an order for ${order.date}.`,
      type: "order_submitted",
      orderId: event.params.orderId,
    });
  },
);

exports.branchOrderUpdated = onDocumentUpdated(
  {document: "branch_orders/{orderId}", region},
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after || after.demo === true) return;
    const orderId = event.params.orderId;
    const branchId = `${after.branch_id || "Branch"}`;
    const statusChanged = before.status !== after.status;
    const pmEdited =
      Number(after.pm_edit_count || 0) > Number(before.pm_edit_count || 0);

    let users = [];
    let message = null;
    if (statusChanged && after.status === "verified") {
      users = await branchSupervisors(branchId);
      message = {
        title: "Order verified",
        body: "The Purchase Manager verified your order.",
        type: "order_verified",
      };
    } else if (statusChanged && after.status === "rejected") {
      users = await branchSupervisors(branchId);
      message = {
        title: "Order rejected",
        body: after.rejection_reason || "Open the order to review the reason.",
        type: "order_rejected",
      };
    } else if (statusChanged && after.status === "assigned") {
      users = uniqueUsers([
        await assignedDriver(after.driver_id),
        await branchSupervisors(branchId),
      ]);
      message = {
        title: "Driver assigned",
        body: `Order ${orderId} is ready for purchasing.`,
        type: "driver_assigned",
      };
    } else if (statusChanged && after.status === "collected") {
      users = uniqueUsers([
        await managers(),
        await branchSupervisors(branchId),
      ]);
      message = {
        title: "Purchase completed",
        body: `Purchases for ${branchId} are ready for delivery.`,
        type: "purchase_completed",
      };
    } else if (statusChanged && after.status === "completed") {
      users = uniqueUsers([
        await managers(),
        await branchSupervisors(branchId),
      ]);
      message = {
        title: "Delivery completed",
        body: `The Driver completed delivery to ${branchId}.`,
        type: "delivery_completed",
      };
    } else if (statusChanged && after.status === "cancelled") {
      users = await managers();
      message = {
        title: "Branch order cancelled",
        body: `${branchId} cancelled order ${orderId}.`,
        type: "order_cancelled",
      };
    } else if (pmEdited) {
      users = await branchSupervisors(branchId);
      message = {
        title: "Order updated by PM",
        body: "Quantities or units changed. Open the order to review them.",
        type: "order_edited",
      };
    } else if (after.status === "pending") {
      users = await managers();
      message = {
        title: "Pending order updated",
        body: `${branchId} changed order ${orderId}.`,
        type: "order_updated",
      };
    }
    if (message) {
      await sendNotification(users, {...message, orderId});
    }
  },
);

exports.orderIssueCreated = onDocumentCreated(
  {document: "branch_orders/{orderId}/issues/{issueId}", region},
  async (event) => {
    const issue = event.data?.data();
    if (!issue) return;
    const order = (
      await db.collection("branch_orders").doc(event.params.orderId).get()
    ).data();
    if (!order) return;
    const users = uniqueUsers([
      await managers(),
      await branchSupervisors(order.branch_id),
    ]);
    await sendNotification(users, {
      title: `${issue.type || "Order"} problem reported`,
      body: issue.details || "Open the order to review the report.",
      type: "order_problem",
      orderId: event.params.orderId,
    });
  },
);
