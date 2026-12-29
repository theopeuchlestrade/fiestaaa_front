import assert from 'node:assert/strict';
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
  const state = { links, session: null, attempts: 0, reset: false, validated: 0, unexpected: [] };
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
        if (!state.session || !data.password) return reply({ error: 'invalid_credentials' }, 401);
        return reply(state.session);
      case 'POST /auth/logout':
        state.session = null;
        return reply({});
      case 'GET /me':
        state.validated++;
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
    ...viewport, locale: 'en-US', serviceWorkers: 'block', baseURL: origin,
  });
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
  const login = async account => {
    const identifier = input('Email or identifier');
    await identifier.click();
    await typeFocused('Email or identifier', account.email);
    await page.keyboard.press('Tab');
    await typeFocused('Password', 'Example-only!' + randomUUID());
    await button('Sign in').click();
    await path('/profile');
    await visible(page.getByRole('group', { name: `Account @${account.handle} ${account.email}` }));
  };
  let step = 'legal pages';
  try {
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
    step = 'reload and logout';
    const validations = fixtures.validated;
    await page.reload();
    await path('/profile');
    await visible(page.getByRole('group', { name: /apricot@example\.test/ }));
    assert(fixtures.validated > validations);
    await button('Log out').click();
    await path('/auth');
    assert.equal(fixtures.session, null);
    step = 'second account';
    await page.goto('/profile');
    await path('/auth');
    await login(accounts[1]);
    assert(!(await page.locator('body').ariaSnapshot()).includes(accounts[0].email));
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
    await button('Retry').click();
    await path('/events/42');
    await visible(page.getByRole('banner', { name: event.name_event }));
    assert.equal(fixtures.attempts, 2);
    step = 'logout before verification';
    await page.goto('/profile');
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
