'use strict';
// __BUILD_ENTRY__ identifies this deployment. The sole public offline asset
// ships inside the worker. Parsing the entire script is the installation gate.
// Do not cache the Flutter shell, a navigation or any other network response.
const offline = `<!doctype html>
<html lang="fr">
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Fiestaaa · Hors connexion</title>
<style>
  body { margin: 0; min-height: 100vh; display: grid; place-items: center;
    font: 1.1rem/1.5 system-ui, sans-serif; color: #271f49; background: #f7f6ff; }
  main { max-width: 24rem; padding: 2rem; }
  h1 { font-size: 1.7rem; }
  a { display: inline-block; padding: .8rem 1.6rem; border-radius: 2rem;
    color: white; background: #5641ce; text-decoration: none; font-weight: bold; }
</style>
<main>
  <strong>Fiestaaa</strong>
  <h1>Hors connexion</h1>
  <p>Reconnectez-vous pour retrouver vos événements et vérifier les dernières modifications.</p>
  <a href="/">Réessayer</a>
</main>
</html>`;

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET' || request.mode !== 'navigate') return;
  const url = new URL(request.url);
  if (url.origin !== self.location.origin || url.search ||
      !['/', '/index.html'].includes(url.pathname)) return;

  // Preserve HTTP errors. Only a transport failure on the public launch
  // route can show the fallback. No writes, retries or request storage.
  event.respondWith(fetch(request, { cache: 'no-store' }).catch(() =>
    new Response(offline, {
      status: 503,
      headers: {
        'Content-Type': 'text/html; charset=utf-8',
        'Cache-Control': 'no-store',
        'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'",
        'Referrer-Policy': 'no-referrer',
      },
    })
  ));
});
