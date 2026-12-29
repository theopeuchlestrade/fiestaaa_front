// Usage: node tool/benchmark_web_startup.mjs http://127.0.0.1:8080
import assert from 'node:assert/strict';
import { chromium } from 'playwright';

const url = new URL(process.argv[2]);
assert.ok(['localhost', '127.0.0.1'].includes(url.hostname), 'Use a local CI image');
const browser = await chromium.launch();
const samples = { cold: [], warm: [] };

async function measure(page, cdp, mode) {
  let bytes = 0;
  const count = ({ encodedDataLength }) => { bytes += encodedDataLength; };
  cdp.on('Network.loadingFinished', count);
  // A fresh tab avoids a forced reload and keeps the warm HTTP cache eligible.
  try {
    await page.goto(url.href, { waitUntil: 'commit', timeout: 60000 });
    const email = page.getByRole('textbox', { name: 'Email ou identifiant' });
    // Trial waits for visibility, stability and hit testing without submitting data.
    await email.click({ trial: true, timeout: 60000 });
    const ms = Math.round(await page.evaluate(() => performance.now()));
    await page.waitForLoadState('networkidle', { timeout: 60000 });
    const sample = { ms, bytes };
    samples[mode].push(sample);
    console.log(mode, sample);
  } finally {
    cdp.off('Network.loadingFinished', count);
  }
}

try {
  for (let pair = 0; pair < 5; pair++) {
    const context = await browser.newContext({
      viewport: { width: 390, height: 844 },
      deviceScaleFactor: 2, isMobile: true, hasTouch: true, locale: 'fr-FR',
    });
    try {
      for (const mode of ['cold', 'warm']) {
        const page = await context.newPage();
        const cdp = await context.newCDPSession(page);
        await cdp.send('Network.enable');
        await cdp.send('Network.emulateNetworkConditions', {
          offline: false, latency: 40, downloadThroughput: 1_500_000,
          uploadThroughput: 500_000, connectionType: 'cellular4g',
        });
        await measure(page, cdp, mode);
        await page.close();
      }
    } finally {
      await context.close();
    }
  }
  for (const [mode, rows] of Object.entries(samples)) {
    const median = key => rows.map(row => row[key]).sort((a, b) => a - b)[2];
    console.log(browser.version(), mode, { medianMs: median('ms'), medianBytes: median('bytes') });
  }
} finally {
  await browser.close();
}
