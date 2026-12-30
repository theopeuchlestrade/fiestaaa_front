// Use raw HTTP. fetch transparently decompresses responses and hides wire size.
import assert from 'node:assert/strict';
import { get } from 'node:http';
import { gunzipSync } from 'node:zlib';

const origin = process.argv[2] ?? 'http://127.0.0.1:8080';

function read(path, encoding) {
  return new Promise((resolve, reject) => {
    const req = get(new URL(path, origin), {
      headers: { 'Accept-Encoding': encoding },
    }, (response) => {
      const chunks = [];
      response.on('data', (data) => chunks.push(data));
      response.on('error', reject);
      response.on('end', () => resolve({
        status: response.statusCode,
        headers: response.headers,
        body: Buffer.concat(chunks),
      }));
    });
    req.setTimeout(15000, () => req.destroy(new Error(`Timeout on ${path}`)));
    req.on('error', reject);
  });
}

async function check(path, type, immutable = false) {
  const identity = await read(path, 'identity');
  const gzip = await read(path, 'gzip');
  assert.equal(identity.headers['content-encoding'], undefined, path);
  assert.equal(gzip.headers['content-encoding'], 'gzip', path);
  for (const { status, headers } of [identity, gzip]) {
    assert.equal(status, 200, path);
    assert.match(headers['content-type'] ?? '', type, path);
    assert.match(headers.vary ?? '', /\baccept-encoding\b/i, path);
    assert.match(headers['content-security-policy'] ?? '', /default-src 'self'/, path);
    const policy = headers['cache-control'] ?? '';
    if (immutable) {
      assert.match(policy, /max-age=31536000/, path);
      assert.match(policy, /\bimmutable\b/, path);
    } else {
      assert.match(policy, /\bno-cache\b/, path);
      assert.doesNotMatch(policy, /\bimmutable\b/, path);
    }
  }
  assert.ok(gunzipSync(gzip.body).equals(identity.body), `Corrupted asset: ${path}`);
  console.log(`${path}: ${identity.body.length} identity bytes, ${gzip.body.length} gzip bytes`);
  return { body: identity.body, size: gzip.body.length };
}

const js = /^(?:application|text)\/javascript\b/;
await check('/', /^text\/html\b/);
const bootstrap = await check('/flutter_bootstrap.js', js);
const main = bootstrap.body.toString().match(/main\.dart\.[0-9a-f]{8}\.js\b/)?.[0];
assert.ok(main, 'Missing content-hashed main.dart JS entry point');
const { size } = await check('/' + main, js, true);
assert.ok(size < 1_700_000, `Main JS exceeds transfer budget: ${size} gzip bytes`);
await check('/canvaskit/canvaskit.wasm', /^application\/wasm\b/);
await check('/firebase-messaging-sw.js', js);
await check('/flutter_service_worker.js', js);
const missingWorker = await read('/missing_service_worker.js', 'identity');
assert.equal(missingWorker.status, 404, 'Do not serve SPA HTML for missing workers');
