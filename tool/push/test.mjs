// Production scripts, real Chromium IndexedDB and a scoped service worker.
// Only Firebase, OS display and the network endpoints are fixtures.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { randomUUID } from 'node:crypto';
import { chromium } from 'playwright';

const source = process.argv[2] ?? 'http://127.0.0.1:8080';
assert.match(source, /^http:\/\/127\.0\.0\.1:\d+$/);
const payload = JSON.parse(await readFile(new URL('web-push-v1.json', import.meta.url)));
const scripts = {};
for (const name of ['push-state', 'reminders', 'firebase-messaging-sw']) {
  const path = '/' + name + '.js';
  const response = await fetch(source + path);
  assert.match(response.headers.get('content-type'), /javascript/);
  scripts[path] = await response.text();
}
const fcm = '/firebase-messaging-sw.js';
assert.equal(scripts[fcm].match(/firebasejs\/13\.4\.0\//g)?.length, 2);
scripts[fcm] = `
  self.shown = [];
  self.registration.showNotification = async (_, options) => self.shown.push(options);
  self.registration.getNotifications = async () => [];
  self.clients.matchAll = async () => [];
  self.clients.openWindow = async path => { self.opened = path; };
  self.firebase = { initializeApp() {}, messaging() {
    return { onBackgroundMessage(handler) { self.background = handler; } };
  }};
` + scripts[fcm].replace(/^importScripts\(.*$/gm, '');
assert(!scripts[fcm].includes('importScripts'));

const server = createServer((req, res) => {
  if (scripts[req.url]) {
    res.setHeader('Content-Type', 'text/javascript');
    return res.end(scripts[req.url]);
  }
  res.setHeader('Content-Type', 'text/html');
  res.end('<script src="/push-state.js"></script><script src="/reminders.js"></script>');
});
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
const origin = 'http://127.0.0.1:' + server.address().port;
const browser = await chromium.launch();
const context = await browser.newContext({ baseURL: origin });
context.setDefaultTimeout(10000);
await context.addInitScript(() => {
  localStorage.fiestaaa_session_generation ??= crypto.randomUUID();
  window.stats = { prompts: 0, scopes: [], routes: [], actions: [], status: '' };
  window.Notification = {
    permission: 'default',
    requestPermission() {
      stats.prompts++;
      return Promise.resolve(this.permission = window.refuse ? 'denied' : 'granted');
    },
  };
  window.firebase_messaging = {
    getMessaging() { return {}; },
    onRegistered(_, observer) { window.refresh = observer.next; return () => {}; },
    onMessage(_, handler) { window.message = handler; return () => {}; },
    async register(_, options) {
      if (options.vapidKey !== 'fixture') throw new Error();
      stats.scopes.push(new URL(options.serviceWorkerRegistration.scope).pathname);
      window.refresh('fixture-a');
    },
    async unregister() { stats.actions.push('unregister'); },
  };
  window.start = (enabled = true, owner = 'first') => fiestaaaReminders.bind(
    owner, enabled, 'fixture', async () => true,
    async id => id && window.revoked ? 'home' : '4102444800',
    async (_, old, binding) => {
      stats.actions.push(!binding ? 'revoke' : old ? 'refresh' : 'register');
      if (binding) window.bound = binding;
      if (window.hold) await new Promise(resolve => { window.complete = resolve; });
      return window.response || 'ok';
    },
    status => { stats.status = status; },
    (destination, id) => stats.routes.push(destination === 'event' ? destination + '/' + id : destination),
  );
});
const page = await context.newPage();
const status = expected => page.waitForFunction(value => stats.status === value, expected);
const actions = () => page.evaluate(() => stats.actions);
const count = worker => worker.evaluate(() => self.shown.length);
async function click(worker, data) {
  return worker.evaluate(async data => {
    self.opened = null;
    const event = new Event('notificationclick');
    event.notification = { data, close() {} };
    let done;
    event.waitUntil = value => { done = value; };
    dispatchEvent(event);
    await done;
    return self.opened;
  }, data);
}
try {
  await page.goto('/');
  await page.evaluate(async () => {
    Object.defineProperty(navigator, 'userAgent', { configurable: true, value: 'iPhone' });
    await start();
    delete navigator.userAgent;
  });
  await status('install');
  await page.evaluate(async () => {
    const saved = window.PushManager;
    window.PushManager = undefined;
    await start();
    window.PushManager = saved;
  });
  await status('unsupported');
  await page.evaluate(() => start(false));
  await page.evaluate(() => fiestaaaReminders.enable());
  await status('hidden');
  await page.evaluate(() => start());
  await status('off');
  assert.equal(await page.evaluate(() => stats.prompts), 0);
  await page.evaluate(() => { window.refuse = true; return fiestaaaReminders.enable(); });
  await status('denied');
  await page.evaluate(() => {
    window.refuse = false;
    Notification.permission = 'default';
    return fiestaaaReminders.enable();
  });
  await status('active');
  assert.deepEqual(await page.evaluate(() => stats.scopes), ['/firebase-cloud-messaging-push-scope']);
  const worker = context.serviceWorkers().find(w => w.url() === origin + fcm);
  assert(worker);
  const binding = await page.evaluate(() => window.bound);
  await page.evaluate(() => window.refresh('fixture-b'));
  await page.waitForFunction(() => stats.actions.includes('refresh'));
  assert.equal(await page.evaluate(() => window.bound), binding);
  const data = { ...payload, web_binding: binding };
  await page.evaluate(data => { message({ data }); message({ data }); }, data);
  await page.locator('button').waitFor();
  await worker.evaluate(data => self.background({ data }), data);
  assert.equal(await count(worker), 0);
  await page.locator('button').click();
  await page.waitForFunction(() => stats.routes[0] === 'event/42');

  const background = { ...data, notification_id: randomUUID() };
  const display = data => worker.evaluate(data => self.background({ data }), data);
  for (const invalid of [
    payload, { ...background, version: 1 }, { ...background, url: 'https://example.test' },
    { ...background, event_id: 42 }, { ...background, event_id: '0' },
    { ...background, event_id: '9007199254740992' }, { ...background, destination: 'friends' },
    { ...background, notification_id: 'not-a-uuid' },
  ]) await display(invalid);
  assert.equal(await count(worker), 0);
  await Promise.all([display(background), display(background)]);
  assert.equal(await count(worker), 1);
  const focused = await worker.evaluate(async () => {
    const app = (await Clients.prototype.matchAll.call(self.clients, {
      type: 'window', includeUncontrolled: true,
    }))[0];
    self.clients.matchAll = async () => [{
      url: app.url, frameType: 'top-level',
      focus: async () => { self.focused = true; },
      postMessage: message => app.postMessage(message),
    }];
    return !!app;
  });
  assert(focused);
  assert.equal(await click(worker, background), null);
  await page.waitForFunction(() => stats.routes.length === 2);
  assert(await worker.evaluate(() => self.focused));
  await worker.evaluate(() => { self.clients.matchAll = async () => []; });
  const path = await click(worker, background);
  assert.match(path, /^\/#reminder-[a-f0-9-]{36}$/);
  await page.goto('/other');
  await page.goto(path);
  assert.equal(page.url(), origin + '/');
  await page.evaluate(() => {
    Notification.permission = 'granted';
    window.revoked = true;
    return start();
  });
  await page.waitForFunction(() => stats.routes[0] === 'home');
  await status('active');
  await page.evaluate(() => { window.response = 'error'; return fiestaaaReminders.disable(); });
  await status('revokeError');
  await page.evaluate(() => { window.response = 'ok'; return fiestaaaReminders.disable(); });
  await status('off');
  assert.deepEqual((await actions()).slice(-4), ['revoke', 'unregister', 'revoke', 'unregister']);
  assert.equal(await click(worker, background), null);

  await page.evaluate(() => { window.response = 'conflict'; return fiestaaaReminders.enable(); });
  await status('conflict');
  await page.evaluate(() => { window.response = 'unavailable'; return fiestaaaReminders.enable(); });
  await status('unavailable');
  await page.evaluate(() => { window.response = 'ok'; window.hold = true; return fiestaaaReminders.enable(); });
  await page.waitForFunction(() => !!window.complete);
  await page.evaluate(() => {
    window.hold = false;
    const pending = fiestaaaReminders.logout();
    window.complete();
    return pending;
  });
  assert.deepEqual((await actions()).slice(-3), ['register', 'revoke', 'unregister']);
  await page.evaluate(() => start(true, 'second'));
  await display({ ...data, notification_id: randomUUID() });
  assert.equal(await count(worker), 1);
  assert.equal(await click(worker, background), null);
  assert.equal(await page.evaluate(() => stats.prompts), 0);
  await page.evaluate(() => fiestaaaReminders.enable());
  await status('active');
  await page.evaluate(() => start(false, 'second'));
  await status('existing');
  const secondData = { ...data, web_binding: await page.evaluate(() => window.bound),
    notification_id: randomUUID() };
  const sibling = await context.newPage();
  await sibling.goto('/');
  await sibling.evaluate(() => { localStorage.fiestaaa_session_generation = crypto.randomUUID(); });
  await page.waitForFunction(async () => await reminderState.edit(record => !record));
  await display(secondData);
  assert.equal(await count(worker), 1);
  assert.equal(await click(worker, secondData), null);
  await sibling.evaluate(() => {
    PushManager.prototype.getSubscription = async () => ({});
    return start(false, 'second');
  });
  await sibling.waitForFunction(() => stats.status === 'legacy');
  await worker.evaluate(() => { indexedDB.open = () => { throw new Error('Storage denied'); }; });
  await display(secondData);
  assert.equal(await count(worker), 1);
  console.log('Synthetic push: opt-in, refresh, guardrails, foreground, background, cold start, revoke and logout passed.');
} finally {
  await browser.close();
  server.close();
}
