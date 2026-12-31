import assert from 'node:assert/strict';
import { checkManifest, checkOffer, checkStandalone } from './install_journeys.mjs';
import { randomUUID } from 'node:crypto';

const api = 'https://api.example.test';
const accounts = ['apricot', 'papaya'].map((handle) => ({
  email: `${handle}@example.test`, handle, public_id: randomUUID(), exp: 4102444800,
}));
const event = {
  event_id: 42, name_event: 'Picnic in the park', description: 'Bring fruit',
  date_event: '2099-06-05', start_time: '10:00:00', address: 'Example park',
  owner_email: 'host@example.test', enabled_features: [],
};

// A fresh in-memory API for each browser context. Never forward test credentials,
// link values or authenticated requests to the network.
async function installFixtures(context, origin) {
  const links = {
    invite: randomUUID(), used: randomUUID(), expired: randomUUID(),
    verify: randomUUID(), stale: randomUUID(), reset: randomUUID(),
  };
  const state = {
    code: '01826473', password: 'Example-only!' + randomUUID(), linked: false, requested: false,
    links, session: null, attempts: 0, reset: false, validated: 0, outage: null, unexpected: [] };
  await context.routeWebSocket('**/*', socket => {
    socket.send(JSON.stringify({ type: 'realtime.ready' }));
    socket.onMessage(data => { if (data === 'ping') socket.send('pong'); });
  });
  await context.route('**/*', async route => {
    const req = route.request();
    const url = new URL(req.url());
    if (url.origin === origin && req.method() === 'GET') return route.continue();
    if (url.origin === 'https://www.gstatic.com' && url.pathname.startsWith('/flutter-canvaskit/')) {
      // Flutter also bundles its renderer in the production image.
      const asset = url.pathname.replace(/^\/flutter-canvaskit\/[^/]+\//, '/canvaskit/');
      const response = await context.request.get(origin + asset, { maxRedirects: 0 });
      return route.fulfill({ response, headers: { ...response.headers(), 'access-control-allow-origin': '*' } });
    }
    if (url.origin !== api) {
      // No live ID provider, Firebase, analytics or remote font dependencies.
      return route.fulfill({ contentType: 'text/javascript', body: '' });
    }
    const headers = {
      'access-control-allow-origin': origin,
      'access-control-allow-credentials': 'true',
      'access-control-allow-methods': 'GET, POST, OPTIONS',
      'access-control-allow-headers': 'content-type,x-fiestaaa-client-version',
    };
    const reply = (json, status = 200) => route.fulfill({ status, json, headers });
    const data = req.postDataJSON() ?? {};
    switch (`${req.method()} ${url.pathname}`) {
      case 'POST /auth/login':
        state.session = accounts.find(user => user.email === data.identifier);
        if (state.linked && data.password !== state.password) return reply({ error: 'invalid_credentials' }, 401);
        if (!state.session || !data.password) return reply({ error: 'invalid_credentials' }, 401);
        return reply(state.session);
      case 'GET /me/login-methods':
        return reply({ password_enabled: state.linked, can_add_password: !state.linked });
      case 'POST /me/password-link/request':
        if (!state.session || state.session.public_id !== data.public_id) break;
        state.requested = true;
        return reply({ status: 'verification_requested' }, 202);
      case 'POST /me/password-link/confirm':
        if (!state.requested || state.session?.public_id !== data.public_id || data.password !== state.password) break;
        if (data.code !== state.code) return reply({ error: 'invalid_or_expired_proof' }, 400);
        state.session = null;
        state.linked = true;
        return reply({ status: 'password_linked' });
      case 'POST /auth/logout':
        state.session = null;
        return reply({});
      case 'GET /me':
        state.validated++;
        if (state.outage === 'offline') return route.abort('internetdisconnected');
        if (state.outage === 'server') return reply({}, 503);
        if (state.outage === 'expired') return reply({}, 401);
        return state.session ? reply(state.session) : reply({ error: 'unauthorized' }, 401);
      case 'POST /auth/verify-email':
        if (data.token === links.verify) return reply({ status: 'setup_required' });
        if (data.token === links.stale) return reply({ error: 'token_expired' }, 410);
        break;
      case 'POST /auth/password-reset/confirm':
        if (data.token !== links.reset || !data.password) break;
        if (state.reset) return reply({ error: 'invalid_or_expired_reset' }, 400);
        state.reset = true;
        return reply({});
      case 'POST /share/claim':
        if (!state.session) break;
        if (data.token === links.used) return reply({ error: 'token_used' }, 410);
        if (data.token === links.expired) return reply({ error: 'token_expired' }, 410);
        if (data.token !== links.invite) break;
        if (++state.attempts === 1) return route.abort('internetdisconnected');
        return reply({ event });
      case 'GET /ws-ticket': return reply({ ticket: randomUUID() });
      case 'GET /events/42': return reply(event);
      case 'GET /events/43': return reply({ ...event, event_id: 43, owner_email: accounts[1].email });
      case 'GET /events/43/group-link':
        return state.group ? reply(state.group) : reply({}, 404);
      case 'POST /events/43/group-link':
        if (state.session !== accounts[1] || data.label !== 'Picnic' || data.date !== event.date_event ||
            data.capacity !== 10 || data.ttl_hours !== 48) break;
        state.group = { label: data.label, date: data.date, active: true,
          capacity: data.capacity, occupied: 0, expires_at: 4102444800 };
        return reply({ token: randomUUID(), expires_at: state.group.expires_at }, 201);
      case 'GET /events/43/invitations':
      case 'GET /events/43/group-responses':
      case 'GET /me/friends':
      case 'GET /events':
      case 'GET /friends/requests':
      case 'GET /my/invitations':
      case 'GET /events/42/invitations':
        return reply([]);
    }
    state.unexpected.push(req.method());
    return reply({ error: 'unexpected_request' }, 400);
  });
  return state;
}

export async function runJourneys(browser, viewport, url, timeoutMs) {
  const origin = new URL(url).origin;
  assert.match(origin, /^http:\/\/127\.0\.0\.1:\d+$/, 'Use the local CI image on IPv4 loopback');
  const context = await browser.newContext({
    ...viewport, locale: 'en-US', baseURL: origin,
    serviceWorkers: browser.browserType().name() === 'chromium' ? 'allow' : 'block',
  });
  if (browser.browserType().name() === 'chromium') {
    await context.addInitScript(() => {
      window.permissionRequests = 0;
      window.Notification = {
        permission: 'default',
        async requestPermission() {
          window.permissionRequests++;
          return this.permission = 'denied';
        },
      };
    });
  }
  const fixtures = await installFixtures(context, origin);
  const { links } = fixtures;
  const page = await context.newPage();
  page.setDefaultTimeout(timeoutMs);
  const visible = locator => locator.first().waitFor({ state: 'visible' });
  const button = name => page.getByRole('button', { name, exact: true });
  const input = label => page.getByLabel(label, { exact: true });
  const path = destination => page.waitForURL(origin + destination);
  // Flutter attaches the editing strategy asynchronously after DOM focus.
  // Wait for the focused semantics input to receive its editor text style.
  const typeFocused = async (label, value) => {
    await page.waitForFunction(label => {
      const field = document.activeElement;
      return field?.getAttribute('aria-label') === label && !!field.style.fontFamily;
    }, label);
    await page.keyboard.insertText(value);
  };
  const login = async (account, password = 'Example-only!' + randomUUID()) => {
    const identifier = input('Email or identifier');
    await identifier.click();
    await typeFocused('Email or identifier', account.email);
    await page.keyboard.press('Tab');
    await typeFocused('Password', password);
    await button('Sign in').click();
    await path('/profile');
    await visible(page.getByRole('group', { name: `Account @${account.handle} ${account.email}` }));
  };
  let step = 'install manifest and icons';
  try {
    const manifest = await checkManifest(context, origin);
    step = 'standalone cold launch without a session';
    await checkStandalone(context, origin, false, viewport.isMobile, timeoutMs);
    step = 'legal pages';
    for (const route of ['/privacy/', '/terms/', '/support/', '/delete-account/']) {
      const response = await page.goto(route);
      assert(response.ok());
      await visible(page.locator('h1:visible'));
    }
    step = 'direct profile and keyboard login';
    const response = await page.goto('/profile');
    assert(response.ok());
    const csp = response.headers()['content-security-policy'] ?? '';
    const connect = csp.split(';').map(rule => rule.trim().split(/\s+/))
      .find(([name]) => name === 'connect-src');
    assert(connect?.some(source => source === api));
    await path('/auth');
    await login(accounts[0]);
    if (browser.browserType().name() === 'chromium') {
      step = 'web reminders require an explicit gesture and handle refusal';
      await visible(button('Enable'));
      assert.equal(await page.evaluate(() => window.permissionRequests), 0);
      await button('Enable').click();
      await visible(page.getByText('Allow notifications in browser settings.', { exact: false }));
      assert.equal(await page.evaluate(() => window.permissionRequests), 1);
    }
    step = 'document metadata';
    assert.equal(await page.locator('html').getAttribute('lang'), 'en');
    assert.equal(await page.locator('meta[name=theme-color]').getAttribute('content'), manifest.theme_color);
    assert.equal(await page.locator('meta[name=description]').getAttribute('content'), manifest.description);
    assert.equal(await page.locator('link[rel=apple-touch-icon]').getAttribute('href'), 'icons/apple-touch-icon.png');
    assert.equal(await page.getByRole('button', { name: /^Install Fiestaaa/ }).count(), 0);
    step = 'reload and logout';
    const validations = fixtures.validated;
    await page.reload();
    await path('/profile');
    await visible(page.getByRole('group', { name: /apricot@example\.test/ }));
    assert(fixtures.validated > validations);
    const assertHints = async (tab, shared) => {
      const flags = await page.evaluate(() => [sessionStorage, localStorage].map(storage => ({
        hint: storage.getItem('fiestaaa_cookie_session') === '1',
        privateData: ['token', 'refresh_token', 'email', 'handle', 'public_id']
          .some(key => storage.getItem('fiestaaa_' + key) !== null),
      })));
      assert.deepEqual(flags, [{ hint: tab, privateData: false }, { hint: shared, privateData: false }]);
    };
    for (const warm of [true, false]) {
      step = (warm ? 'warm' : 'cold') + ' session outage';
      await page.evaluate(warm => {
        (warm ? localStorage : sessionStorage).removeItem('fiestaaa_cookie_session');
      }, warm);
      fixtures.outage = warm ? 'offline' : 'server';
      await page.reload();
      await visible(button('Retry'));
      await assertHints(warm, !warm);
      assert(!(await page.locator('body').ariaSnapshot()).includes(accounts[0].email));
      fixtures.outage = null;
      await button('Retry').click();
      await path('/profile');
      await visible(page.getByRole('group', { name: /apricot@example\.test/ }));
      await assertHints(true, true);
    }
    step = 'confirmed expiry';
    fixtures.outage = 'expired';
    await page.reload();
    await path('/auth');
    await assertHints(false, false);
    fixtures.outage = null;
    await login(accounts[0]);
    step = 'second tab before logout';
    const other = await context.newPage();
    await other.goto('/profile');
    await visible(other.getByRole('group', { name: /apricot@example\.test/ }));
    await page.bringToFront();
    step = 'explicit logout';
    await button('Log out').click();
    await path('/auth');
    assert.equal(fixtures.session, null);
    await assertHints(false, false);
    step = 'logout in other tab';
    await other.waitForURL(origin + '/auth');
    await other.close();
    if (browser.browserType().name() === 'chromium') {
      step = 'offline launch after logout';
      assert(await page.evaluate(() => !!navigator.serviceWorker.controller));
      await context.setOffline(true);
      const offline = await context.newPage();
      await offline.goto('/');
      await visible(offline.getByRole('heading', { name: 'Hors connexion' }));
      assert(!(await offline.content()).includes(accounts[0].email));
      assert.deepEqual(await offline.evaluate(() => caches.keys()), []);
      await offline.close();
      await context.setOffline(false);
    }
    step = 'second account';
    await page.goto('/profile');
    await path('/auth');
    await login(accounts[1]);
    assert(!(await page.locator('body').ariaSnapshot()).includes(accounts[0].email));
    step = 'request sign-in alternative';
    await button('Add a password').click();
    await button('Send a code').click();
    step = 'confirm sign-in alternative';
    for (const [label, value] of [
      ['8-digit code', fixtures.code], ['Password', fixtures.password], ['Confirm password', fixtures.password],
    ]) {
      await visible(input(label));
      await input(label).focus();
      step = 'confirm type ' + label;
      await typeFocused(label, value);
    }
    step = 'confirm submit';
    await button('Confirm and sign out').click();
    await path('/auth');
    assert(fixtures.linked && !fixtures.session);
    await assertHints(false, false);
    step = 'fresh password sign-in';
    await login(accounts[1], fixtures.password);
    assert.equal(fixtures.session.public_id, accounts[1].public_id);
    await button('Add a password').click();
    await visible(page.getByText('Password sign-in is enabled.'));
    step = 'owner group replies';
    await page.goto('/events/43/participants');
    await button('Group replies').click();
    step = 'private label approval';
    const label = 'Public label (1–80 characters)';
    await input(label).click();
    await typeFocused(label, 'Picnic');
    await page.getByRole('checkbox', { name: /I approve this label/ }).click();
    step = 'group link creation';
    await button('Enable sharing').click();
    await button('Show QR').click();
    step = 'local QR dialog';
    await button('Close').click();
    assert(fixtures.group?.active);
    for (const [key, text] of [
      ['used', 'This invitation link has already been used.'],
      ['expired', 'Share link invalid or expired.'],
    ]) {
      step = key + ' invitation';
      await page.goto('/link?shareToken=' + links[key]);
      await path('/events');
      await visible(page.getByText(text));
    }
    step = 'interrupted invitation and retry';
    await page.goto('/link?shareToken=' + links.invite);
    await visible(page.getByRole('group', { name: 'Network unavailable' }).or(page.getByText('Network unavailable')));
    assert.equal(await page.evaluate(() => window.fiestaaaInstall.available()), false);
    await button('Retry').click();
    await path('/events/42');
    await visible(page.getByRole('banner', { name: event.name_event }));
    assert.equal(fixtures.attempts, 2);
    step = 'browser back after invitation';
    await page.goBack();
    await path('/events');
    step = 'standalone cold launch with a verified session';
    await checkStandalone(context, origin, true, viewport.isMobile, timeoutMs);
    await page.bringToFront();
    step = 'optional install and persistent dismissal';
    await checkOffer(page, viewport.isMobile);
    step = 'cookie switch on foreground';
    fixtures.session = accounts[0];
    await page.evaluate(() => document.dispatchEvent(new Event('visibilitychange')));
    await path('/events');
    step = 'logout before verification';
    await page.goto('/profile');
    await visible(page.getByRole('group', { name: /apricot@example\.test/ }));
    await button('Log out').click();
    await path('/auth');
    step = 'expired verification';
    await page.goto('/link?verifyEmailToken=' + links.stale);
    await path('/auth');
    await visible(page.getByText('This verification link is invalid or expired.'));
    step = 'registration setup';
    await page.goto('/link?verifyEmailToken=' + links.verify);
    await path('/auth');
    await visible(input('Confirm password'));
    for (const reused of [false, true]) {
      step = reused ? 'used reset' : 'valid reset';
      await page.goto('/reset-password?token=' + links.reset);
      await path('/reset-password');
      const password = 'Example-only!' + randomUUID();
      for (const label of ['New password', 'Confirm password']) {
        await input(label).click();
        await typeFocused(label, password);
      }
      await button('Save password').click();
      await visible(page.getByText(reused ? 'Request failed. Check the password or request a new link.' : 'Password updated'));
    }
    step = 'API request contract';
    assert.deepEqual(fixtures.unexpected, []);
  } catch {
    // Playwright diagnostics may include link values and filled credentials.
    // Log only a constant step name and the browser/viewport from the runner.
    throw new Error('Failure during ' + step);
  } finally {
    await context.close();
  }
}
