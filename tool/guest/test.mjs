import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { chromium, webkit } from 'playwright';

const origin = process.argv[2] ?? 'http://127.0.0.1:8080';
assert.match(origin, /^http:\/\/127\.0\.0\.1:\d+$/);
const api = 'https://api.example.test';
const token = randomUUID();
const unavailable = randomUUID();
const label = '<Private picnic>';
const replies = new Map();
let stage;

async function guest(browser, locale) {
  const context = await browser.newContext({
    locale, viewport: { width: 360, height: 740 }, serviceWorkers: 'block',
  });
  const page = await context.newPage();
  page.setDefaultTimeout(7500);
  const state = { context, page, network: [], violations: 0, calls: 0, requests: [], lost: false };
  page.on('console', message => {
    if (message.text().includes(token) || message.text().includes(unavailable)) state.violations++;
  });
  page.on('pageerror', () => state.violations++);
  await page.addInitScript(() => {
    const original = window.fetch;
    window.validExchange = true;
    window.fetch = function(url, options) {
      window.validExchange &&= location.pathname === '/i' && !location.search && !location.hash &&
        options.credentials === 'omit' && options.redirect === 'error' &&
        options.cache === 'no-store' && options.referrerPolicy === 'no-referrer';
      return original.call(this, url, options);
    };
  });
  await context.route('**/*', async route => {
    const req = route.request();
    const url = new URL(req.url());
    if (url.search || url.hash || req.headers().referer || req.headers().authorization ||
        req.headers().cookie || req.url().includes(token)) state.violations++;
    state.network.push([req.method(), url.pathname]);
    if (url.origin === origin && ['/i', '/i/'].includes(url.pathname) && req.method() === 'GET') {
      return route.continue();
    }
    const group = url.pathname;
    if (url.origin !== api || req.method() !== 'POST' ||
        !['/group/preview', '/group/respond', '/group/correct'].includes(group)) {
      state.violations++;
      return route.abort();
    }
    state.calls++;
    const data = req.postDataJSON();
    const headers = { 'access-control-allow-origin': origin, 'cache-control': 'private, no-store' };
    const send = (status, json) => route.fulfill({ status, headers, ...(json ? { json } : {}) });
    if (data.token !== token) return send(410, { error: 'group_unavailable' });
    if (group === '/group/preview') {
      return send(200, { label, date: '2030-07-14', address: 'NEVER RENDER' });
    }
    if (data.name === 'Full' && data.attending) return send(409, { error: 'group_full' });
    if (group === '/group/respond') {
      state.requests.push(data.request_id);
      const old = replies.get(data.request_id);
      if (old) {
        if (old.name !== data.name || old.attending !== data.attending) state.violations++;
        return send(200, old.receipt);
      }
      const receipt = { response_id: randomUUID(), correction_token: randomUUID() };
      replies.set(data.request_id, { name: data.name, attending: data.attending, receipt, state });
      if (state.lost) {
        state.lost = false;
        return route.abort('internetdisconnected');
      }
      return send(201, receipt);
    }
    const own = [...replies.values()].find(reply => reply.state === state);
    if (!own || own.corrected || own.receipt.response_id !== data.response_id ||
        own.receipt.correction_token !== data.correction_token) {
      state.violations++;
      return send(410, { error: 'group_unavailable' });
    }
    Object.assign(own, { corrected: true, name: data.name, attending: data.attending });
    return send(204);
  });
  return state;
}

async function run(engine) {
  const browser = await engine.launch();
  try {
    replies.clear();
    const a = await guest(browser, 'en-US');
    const b = await guest(browser, 'fr-FR');
    stage = 'headers and truncated link';
    for (const path of ['/i', '/i/']) {
      const response = await a.page.goto(origin + path + '#incomplete');
      assert(response.status() === 200 && !response.request().redirectedFrom());
      const headers = response.headers();
      assert.match(headers['cache-control'], /private, no-store/);
      assert.equal(headers['referrer-policy'], 'no-referrer');
      assert.match(headers['x-robots-tag'], /noindex/);
      assert.match(headers['content-security-policy'], /script-src 'sha256-/);
      assert((await response.body()).length < 24000);
      await a.page.getByText(/Incomplete link/).waitFor();
      assert.equal(a.page.url(), origin + '/i');
    }
    assert.equal(a.calls, 0);
    stage = 'unavailable or revoked invitation';
    await a.page.goto(origin + '/i#' + unavailable);
    await a.page.getByText(/invalid, expired or disabled/).waitFor();
    stage = 'anonymous preview and language';
    for (const { page } of [a, b]) {
      await page.goto(origin + '/i#' + token);
      await page.getByRole('heading', { name: label }).waitFor();
      assert.equal(page.url(), origin + '/i');
      assert(!(await page.locator('body').innerText()).includes('NEVER RENDER'));
      assert.equal(await page.title(), 'Invitation · Fiestaaa');
      assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
    }
    await b.page.getByRole('button', { name: 'English' }).click();
    await b.page.getByRole('button', { name: 'Français' }).click();
    stage = 'lost response and idempotent retry';
    a.lost = true;
    await a.page.getByLabel('Yes').focus();
    await a.page.keyboard.press('Space');
    await a.page.getByLabel('First name or nickname').fill('A');
    await a.page.keyboard.press('Enter');
    await a.page.getByText(/Submission unconfirmed/).waitFor();
    await a.page.getByRole('button', { name: 'Retry' }).click();
    await a.page.getByText(/Reply saved/).waitFor();
    assert(a.requests.length === 2 && a.requests[0] === a.requests[1]);
    stage = 'full and independent decline';
    await b.page.getByLabel('Oui').check();
    await b.page.getByLabel('Prénom ou pseudo').fill('Full');
    await b.page.getByRole('button', { name: 'Envoyer ma réponse' }).click();
    await b.page.getByText(/Plus de place/).waitFor();
    await b.page.getByLabel('Non', { exact: true }).check();
    await b.page.getByRole('button', { name: 'Envoyer ma réponse' }).click();
    await b.page.getByText(/Réponse enregistrée/).waitFor();
    assert.equal(replies.size, 2);
    stage = 'two independent corrections';
    for (const [state, edit, name, submit, done] of [
      [a, 'Edit my reply', 'Ada', 'Save changes', /Changes saved/],
      [b, 'Corriger ma réponse', 'Ben', 'Enregistrer la correction', /Correction enregistrée/],
    ]) {
      const { page } = state;
      await page.getByRole('button', { name: edit }).click();
      await page.getByRole('textbox').fill(name);
      await page.getByRole('button', { name: submit }).click();
      await page.getByText(done).waitFor();
      assert.equal(await page.getByRole('button', { name: edit }).count(), 0);
      assert(await page.evaluate(() => window.validExchange && !sessionStorage.length && !localStorage.length));
      await page.reload();
      await page.getByText(/Incomplete link|Lien incomplet/).waitFor();
      assert.equal(state.violations, 0);
    }
    assert.deepEqual([...replies.values()].map(({ name, attending }) => [name, attending]), [['Ada', true], ['Ben', false]]);
    console.log(`${engine.name()} guest checks passed. Only GET /i or /i/ and JSON POSTs to /group/{preview,respond,correct}. No third-party or Flutter requests.`);
  } finally {
    await browser.close();
  }
}

for (const engine of [chromium, webkit]) {
  try {
    await run(engine);
  } catch {
    // Playwright diagnostics may include the input URL or the submitted name.
    console.error(`${engine.name()} guest failure during ${stage}`);
    process.exitCode = 1;
  }
}
