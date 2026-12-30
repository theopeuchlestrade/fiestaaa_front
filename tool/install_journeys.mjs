import assert from 'node:assert/strict';
import { PNG } from 'pngjs';

export async function checkManifest(context, origin) {
  const url = new URL('/manifest.json', origin);
  const response = await context.request.get(url.href);
  assert(response.ok() && response.headers()['content-type'].includes('json'));
  const manifest = await response.json();
  // Before the upgrade, "." resolved against /manifest.json was the app ID.
  const legacy = new URL('.', url).href;
  for (const field of ['id', 'scope', 'start_url']) {
    assert.equal(manifest[field], '/');
    assert.equal(new URL(manifest[field], url).href, legacy);
  }
  assert.equal(manifest.name, 'Fiestaaa');
  assert.equal(manifest.short_name, manifest.name);
  assert.equal(manifest.lang, 'fr');
  const html = await (await context.request.get(origin + '/')).text();
  assert(html.includes('<html lang="fr">'));
  assert(html.includes('rel="manifest" href="manifest.json"'));
  assert.equal(manifest.display, 'standalone');
  assert.equal(manifest.orientation, 'any');
  assert.equal(manifest.prefer_related_applications, false);
  assert.equal(manifest.theme_color, '#6F63F6');
  assert.equal(manifest.background_color, manifest.theme_color);
  assert.match(manifest.description, /événements privés/);

  async function checkIcon(src, size, maskable) {
    const asset = new URL(src, url);
    assert.equal(asset.origin, origin);
    const response = await context.request.get(asset.href);
    assert(response.ok() && response.headers()['content-type'].includes('image/png'));
    const image = PNG.sync.read(await response.body());
    assert(image.width === size && image.height === size);
    let mark = 0;
    for (let i = 0; i < size * size; i++) {
      assert.equal(image.data[4 * i + 3], 255);
      // The white party popper must survive a circular launcher mask.
      if (image.data[4 * i] < 160) continue;
      mark++;
      if (maskable) {
        const x = i % size + 0.5;
        const y = Math.floor(i / size) + 0.5;
        assert(Math.hypot(x - size / 2, y - size / 2) <= size * 0.4);
      }
    }
    assert(mark > size * size * 0.05);
  }
  for (const size of [192, 512]) {
    for (const purpose of ['any', 'maskable']) {
      const icon = manifest.icons.find(icon =>
        icon.sizes === `${size}x${size}` && (icon.purpose ?? 'any') === purpose);
      assert.equal(icon.type, 'image/png');
      await checkIcon(icon.src, size, purpose === 'maskable');
    }
  }
  await checkIcon('/icons/apple-touch-icon.png', 180, false);
  return manifest;
}

export async function checkStandalone(context, origin, signedIn, mobile, timeoutMs) {
  const page = await context.newPage();
  page.setDefaultTimeout(timeoutMs);
  try {
    await page.addInitScript(apple => {
      sessionStorage.setItem('fiestaaa_install_eligible', '1');
      if (apple) {
        Object.defineProperty(navigator, 'standalone', { value: true });
      } else {
        const media = window.matchMedia.bind(window);
        window.matchMedia = query => {
          const result = media(query);
          if (query === '(display-mode: standalone)') {
            Object.defineProperty(result, 'matches', { value: true });
          }
          return result;
        };
      }
    }, context.browser().browserType().name() === 'webkit');
    if (mobile) await page.setViewportSize({ width: 844, height: 390 });
    await page.goto('/');
    await page.waitForURL(origin + (signedIn ? '/events' : '/auth'));
    if (signedIn) {
      await page.goto('/profile');
      await page.getByRole('group', { name: /papaya@example\.test/ }).waitFor();
      assert.equal(await page.getByRole('button', { name: /^Install Fiestaaa/ }).count(), 0);
    } else {
      await page.getByLabel('Email or identifier', { exact: true }).waitFor();
    }
    assert.equal(await page.evaluate(() => window.fiestaaaInstall.available()), false);
    assert.match(await page.locator('meta[name=viewport]').getAttribute('content'), /viewport-fit=contain/);
    assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
  } finally {
    await page.close();
  }
}

export async function checkOffer(page, mobile) {
  const install = page.getByRole('button', { name: /^Install Fiestaaa/ });
  const chromium = page.context().browser().browserType().name() === 'chromium';
  await page.goto('/profile');
  await install.waitFor();
  if (chromium) {
    // The browser owns the native sheet. Simulate only its one-shot event.
    assert(await page.evaluate(() => {
      const event = new Event('beforeinstallprompt', { cancelable: true });
      window.promptCount = 0;
      event.prompt = async () => { window.promptCount++; };
      event.userChoice = Promise.resolve({ outcome: 'dismissed' });
      return !window.dispatchEvent(event);
    }));
  } else if (mobile) {
    await page.evaluate(() => Object.defineProperty(navigator, 'userAgent', { value: 'iPhone' }));
  }
  await install.click();
  if (chromium) {
    await page.waitForFunction(() => window.promptCount === 1);
  } else {
    await page.getByText(mobile ? /Add to Home Screen/ : /Add to Dock/).waitFor();
    await page.getByRole('button', { name: 'Close', exact: true }).click();
  }
  await install.waitFor({ state: 'hidden' });
  await page.reload();
  await page.getByRole('group', { name: /papaya@example\.test/ }).waitFor();
  assert.equal(await install.count(), 0);
}
