# Offline launch and retirement

## Registrations

| Script | Scope | Owner |
| --- | --- | --- |
| `/flutter_service_worker.js` | `/` | Fiestaaa bootstrap |
| `/firebase-messaging-sw.js` | `/firebase-cloud-messaging-push-scope` | [Web reminders](web-reminders.md), explicitly passing this registration to the SDK |
| `/assets/packages/flutter_local_notifications_web/web/notifications_service_worker.js?v=2.1.0` | directory containing the script | Local notifications plugin, when initialized |

The stock Flutter 3.50 loader with service worker settings checks for a
registration first. A clean profile can have no root registration. On a
returning profile it can serve a cleanup script that unregisters itself and
navigates controlled tabs. Docker builds now omit these loader settings and
run `bash tool/offline/build.sh` after the hashed release build. This replaces
the stub at its original path and adds an explicit registration to the
bootstrap. A bare Flutter development build skips this last step.

A new browser profile installs one root registration. Existing root
registrations (including an old version query) update in place. The bootstrap
does not wait for service workers to start Flutter. The server must serve
JavaScript with revalidation, including for URLs with old query strings.
Keep the plugin's fixed script alias and use only the dedicated Firebase
scope. Passing the root registration to Firebase could replace the controller.

## What survives offline

The allowlist contains **one document**, embedded in the installed worker.
Its version follows the build's hashed Dart entry point and the worker bytes.
There are no runtime downloads to precache, no CacheStorage entries to clean
up and no user data in the document. Incomplete worker downloads cannot
activate. The browser retires superseded scripts after clients close. Never
delete unknown caches or unregister other scopes.

Only a network failure on an exact GET navigation to `/` or `/index.html`
without a query can return that document (503, no-store). Link and recovery
routes, private pages, avatars, API calls and writes get no fallback. The web
client signals offline state, never queues requests and requires an online
retry. The warning uses browser connectivity events, which cannot establish
that the API is healthy. Online HTTP errors pass through. The offline page
does not echo URLs or restore form data.

Updates wait for all controlled tabs to close. Users should finish or copy
drafts first. No worker reloads tabs. The app itself remains network-first.
Storage eviction, disabled workers or a first visit without connectivity
can still produce a browser error.

## Checks

Build and serve the synthetic CI image as in [browser journeys](web-journeys.md).
Run `node tool/offline/test.mjs http://127.0.0.1:8080`. The test uses a
loopback server with the built worker, the two notification scripts and a
stub for the Firebase SDK. It tests scope coexistence, interrupted install,
two tabs, drafts, N → N+1 → N, offline restart, retry and retirement. It
does not request push credentials or test remote delivery. Chromium browser
journeys separately verify the real Flutter logout path with the worker.

For a standalone check, use a test origin on HTTPS or localhost. Install
from the browser, open online, close all app windows, disable networking,
then launch from the home screen. Check for the neutral page, restore
connectivity and select **Réessayer**. Repeat after logout. Verify the
absence of account details and private requests in CacheStorage. Record OS,
browser and actual display mode separately from viewport tests.

## Controlled rollback

1. Build the current image with `--build-arg FIESTAAA_OFFLINE_MODE=retire`.
   Confirm the same worker URL serves `tool/offline/retire.js`. This is the
   only worker allowed to skip waiting. It removes its own registration
   without navigating open tabs.
2. Serve that worker before reverting assets. On a returning profile, reconnect,
   visit the site, close existing tabs and verify the root registration goes
   away while the two notification scopes remain if previously registered.
3. Keep the retirement response available at the same path through rollback
   for returning clients, including requests with a version query. If necessary
   pin that path independently at the proxy. Reverting the image alone cannot
   retire installed workers. Offline clients cannot receive the retirement
   until they reconnect. Re-enable the active build only after verification.
