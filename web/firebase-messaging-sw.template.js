// Firebase Messaging service worker template.
// Values are filled from your .env file via tool/generate_firebase_sw.dart.

self.FIREBASE_PROJECT_ID = "{{FIREBASE_PROJECT_ID}}";
self.FIREBASE_STORAGE_BUCKET = "{{FIREBASE_STORAGE_BUCKET}}";
self.FIREBASE_MESSAGING_SENDER_ID = "{{FIREBASE_MESSAGING_SENDER_ID}}";
self.FIREBASE_WEB_API_KEY = "{{FIREBASE_WEB_API_KEY}}";
self.FIREBASE_WEB_APP_ID = "{{FIREBASE_WEB_APP_ID}}";
self.FIREBASE_WEB_MEASUREMENT_ID = "{{FIREBASE_WEB_MEASUREMENT_ID}}";
self.FIREBASE_AUTH_DOMAIN = "{{FIREBASE_AUTH_DOMAIN}}";

{{PUSH_STATE}}

// Install before Firebase. SDK auto-display must never surface a legacy
// notification payload or navigate a URL supplied by a message.
self.addEventListener('push', event => {
  try {
    const message = event.data.json();
    if (!message.notification && !message.fcmOptions && reminderState.valid(message.data)) return;
  } catch { /* malformed delivery */ }
  event.stopImmediatePropagation();
});

self.addEventListener('notificationclick', event => {
  event.stopImmediatePropagation();
  event.notification.close();
  event.waitUntil(openReminder(event.notification.data).catch(() => {}));
});

async function openReminder(data) {
  const nonce = crypto.randomUUID();
  const accepted = await reminderState.edit((state, write) => {
    if (!reminderState.matches(state, data)) return false;
    state.pending = { nonce, data, until: Date.now() + 60000 };
    write(state);
    return true;
  });
  if (!accepted) return;
  const windows = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
  const app = windows.find(client => {
    const url = new URL(client.url);
    return url.origin === self.location.origin && client.frameType === 'top-level' &&
      /^\/(?:$|events(?:\/|$)|profile$|friends$)/.test(url.pathname);
  });
  if (app) {
    await app.focus();
    app.postMessage({ type: 'fiestaaa-reminder', nonce });
  } else {
    await self.clients.openWindow('/#reminder-' + nonce);
  }
}

importScripts('https://www.gstatic.com/firebasejs/13.4.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/13.4.0/firebase-messaging-compat.js');

const firebaseConfig = {
  apiKey: self.FIREBASE_WEB_API_KEY || "",
  authDomain:
    self.FIREBASE_AUTH_DOMAIN ||
    (self.FIREBASE_PROJECT_ID
      ? `${self.FIREBASE_PROJECT_ID}.firebaseapp.com`
      : ""),
  projectId: self.FIREBASE_PROJECT_ID || "",
  storageBucket: self.FIREBASE_STORAGE_BUCKET || "",
  messagingSenderId: self.FIREBASE_MESSAGING_SENDER_ID || "",
  appId: self.FIREBASE_WEB_APP_ID || "",
  measurementId: self.FIREBASE_WEB_MEASUREMENT_ID || ""
};

const hasConfig = Boolean(
  firebaseConfig.apiKey &&
    firebaseConfig.projectId &&
    firebaseConfig.messagingSenderId &&
    firebaseConfig.appId
);

if (hasConfig) {
  firebase.initializeApp(firebaseConfig);
  firebase.messaging().onBackgroundMessage(({ data }) => showReminder(data).catch(() => {}));

  async function showReminder(data) {
    if (!await reminderState.claim(data)) return;
    if (!await reminderState.edit(s => reminderState.matches(s, data))) return;
    await self.registration.showNotification('Fiestaaa', {
      body: 'Une nouveauté vous attend dans Fiestaaa.',
      tag: 'fiestaaa-reminder-' + data.notification_id,
      data,
    });
    // Logout could have completed between the claim and OS presentation.
    if (!await reminderState.edit(s => reminderState.matches(s, data))) {
      for (const notification of await self.registration.getNotifications()) {
        if (notification.data?.web_binding === data.web_binding) notification.close();
      }
    }
  }
}
