// Exercise a real browser's service-worker lifecycle without contacting any
// push provider or using an account. Use only assets from the local CI image.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { setTimeout as delay } from 'node:timers/promises';
import { chromium } from 'playwright';

const source = process.argv[2] ?? 'http://127.0.0.1:8080';
assert.match(source, /^http:\/\/127\.0\.0\.1:\d+$/);
const root = '/flutter_service_worker.js';
const fcm = '/firebase-messaging-sw.js';
const plugin = '/assets/packages/flutter_local_notifications_web/web/notifications_service_worker.js';
const local = name => readFile(new URL(name, import.meta.url), 'utf8');
async function script(path) {
  const response = await fetch(source + path);
  assert.equal(response.status, 200);
  assert.match(response.headers.get('content-type'), /javascript/);
  return response.text();
}

const registration = await local('register.js');
const bootstrap = await script('/flutter_bootstrap.js');
assert(bootstrap.endsWith(registration));
const original = await script(root);
assert.match(original, /main\.dart\.[0-9a-f]{8}\.js/);
const upgrade = original.replace('Hors connexion</h1>', 'Hors connexion V2</h1>');
assert.notEqual(original, upgrade);
const retirement = await local('retire.js');
const scripts = {
  [plugin]: await script(plugin),
  [fcm]: (await script(fcm)).replace(/^importScripts\(.*$/gm, ''),
  '/register.js': registration,
};
assert(!scripts[fcm].includes('importScripts'));
scripts[fcm] = `self.firebase = {
  initializeApp() {}, messaging() { return { onBackgroundMessage() {} }; }
};\n` + scripts[fcm];

let version = original;
let writes = 0;
const server = createServer((req, res) => {
  const path = new URL(req.url, 'http://localhost').pathname;
  res.setHeader('Cache-Control', 'no-store');
  if (req.method !== 'GET') writes++;
  if (path === root || scripts[path]) {
    res.setHeader('Content-Type', 'application/javascript');
    return res.end(path === root ? version : scripts[path]);
  }
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  res.end('<input name="draft"><script src="/register.js"></script>');
});
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
const origin = 'http://127.0.0.1:' + server.address().port;
const browser = await chromium.launch();
const context = await browser.newContext({ baseURL: origin });
context.setDefaultTimeout(12000);
async function until(tab, predicate) {
  const end = Date.now() + 12000;
  while (!await tab.evaluate(predicate)) {
    assert(Date.now() < end, 'Worker state transition timed out');
    await delay(50);
  }
}
async function open() {
  const tab = await context.newPage();
  await tab.goto('/');
  return tab;
}
async function checkOffline(tab, title) {
  await context.setOffline(true);
  await tab.goto('/');
  assert.equal(await tab.locator('h1').innerText(), title);
  assert.equal(await tab.locator('input').count(), 0);
  await context.setOffline(false);
  await tab.getByRole('link', { name: 'Réessayer' }).click();
  await tab.locator('input').waitFor();
}
async function change(tab, next) {
  version = next;
  await tab.evaluate(async () => (await navigator.serviceWorker.ready).update().then(() => true));
  await until(tab, async () => !!(await navigator.serviceWorker.ready).waiting);
  await tab.getByText('Mise à jour prête', { exact: false }).waitFor();
}
try {
  const first = await open();
  await until(first, async () => !!(await navigator.serviceWorker.ready).active);
  await first.reload();
  await first.evaluate(async ({ fcm, plugin }) => {
    await caches.open('other-app');
    await navigator.serviceWorker.register(fcm, { scope: '/firebase-cloud-messaging-push-scope' });
    await navigator.serviceWorker.register(plugin + '?v=2.1.0');
  }, { fcm, plugin });
  const registrations = tab => tab.evaluate(async () =>
    (await navigator.serviceWorker.getRegistrations()).map(r => new URL(r.scope).pathname).sort());
  const pushScopes = [plugin.slice(0, plugin.lastIndexOf('/') + 1), '/firebase-cloud-messaging-push-scope'];
  await until(first, async () =>
    (await navigator.serviceWorker.getRegistrations()).filter(r => r.active).length === 3);
  assert.deepEqual(await registrations(first), ['/', ...pushScopes]);

  const second = await open();
  await second.locator('input').fill('unsaved draft');
  await context.setOffline(true);
  await second.getByText('Données potentiellement obsolètes', { exact: false }).waitFor();
  assert(await second.evaluate(async () => {
    const calls = [
      fetch('/', { method: 'POST' }), fetch('/api/events'), fetch('/avatars/one'),
      fetch('/link?code=example'), fetch('/?invite=example'),
    ];
    return (await Promise.allSettled(calls)).every(call => call.status === 'rejected');
  }));
  await context.setOffline(false);
  version = original.slice(0, original.indexOf('</main>')); // interrupted script
  assert(await first.evaluate(async () =>
    (await navigator.serviceWorker.ready).update().then(() => false, () => true)));
  await checkOffline(first, 'Hors connexion');
  await change(first, upgrade);
  await first.close();
  assert.equal(await second.locator('input').inputValue(), 'unsaved draft');
  await second.close();

  const upgraded = await open();
  await checkOffline(upgraded, 'Hors connexion V2');
  await change(upgraded, original);
  await upgraded.close();
  await context.setOffline(true);
  const returned = await open();
  assert.equal(await returned.locator('h1').innerText(), 'Hors connexion');
  await context.setOffline(false);
  await returned.reload();
  await returned.locator('input').fill('preserve on retirement');
  version = retirement;
  await returned.evaluate(async () => (await navigator.serviceWorker.ready).update().then(() => true));
  await until(returned, async () => !(await navigator.serviceWorker.getRegistration('/')));
  await until(returned, async () => (await navigator.serviceWorker.getRegistrations()).length === 2);
  assert.deepEqual(await registrations(returned), pushScopes);
  assert.deepEqual(await returned.evaluate(() => caches.keys()), ['other-app']);
  assert.equal(await returned.locator('input').inputValue(), 'preserve on retirement');
  assert.equal(writes, 0);
  console.log('Offline launch, scoped notifications, partial update, drafts, N → N+1 → N and retirement passed.');
} finally {
  await browser.close();
  server.close();
}
