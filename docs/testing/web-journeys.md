# Browser journeys

The required **Web Container Build** job in [Frontend CI](../../.github/workflows/ci.yml)
runs the existing Chromium startup, paint and CSP smoke check, then these
journeys on the same local Nginx image. Both steps must pass.

| Engine | Desktop | Mobile viewport |
| --- | --- | --- |
| Chromium | 1366 × 900 | 390 × 844, touch, 2× |
| WebKit | 1366 × 900 | 390 × 844, touch, 2× |

The browser follows real Flutter redirects and renders the release bundle.
Each case uses a new context and an in-memory API at `https://api.example.test`.
The fixture replaces identity providers, Firebase, remote fonts and WebSockets.
CanvasKit comes from the image. Service workers are blocked so they cannot
bypass request interception. These tests cover browser UI and navigation.
They do not certify cookie policy against a real backend, provider login,
installed PWA behavior, notification delivery or physical iPhone support.

## Local reproduction

From the repository root with Node 22 and Docker BuildKit, build using only
synthetic configuration. Do not source developer or production credentials.

```sh
npm ci
npx playwright install --with-deps chromium webkit
FIREBASE_WEB_API_KEY=test-web-api-key FIESTAAA_FCM_VAPID_KEY=test-vapid-key \
  docker build -t fiestaaa-web:journeys \
  --secret id=FIREBASE_WEB_API_KEY \
  --secret id=FIESTAAA_FCM_VAPID_KEY \
  --build-arg FIESTAAA_API_BASE_URL=https://api.example.test \
  --build-arg FIESTAAA_APP_BASE_URL=https://fiestaaa.example.test \
  --build-arg FIESTAAA_APPLE_REDIRECT_URI=https://fiestaaa.example.test/auth/callback \
  --build-arg FIESTAAA_APPLE_SERVICE_ID=com.example.fiestaaa.web \
  --build-arg FIESTAAA_GOOGLE_WEB_CLIENT_ID=test-web-client-id.apps.googleusercontent.com \
  --build-arg FIREBASE_MESSAGING_SENDER_ID=123456789012 \
  --build-arg FIREBASE_PROJECT_ID=fiestaaa-test \
  --build-arg FIREBASE_STORAGE_BUCKET=fiestaaa-test.firebasestorage.app \
  --build-arg FIREBASE_WEB_APP_ID=1:123456789012:web:testappid .
docker run --rm -p 127.0.0.1:8080:8080 fiestaaa-web:journeys
```

Run the following in a second terminal. Stop the local container with Ctrl+C
when done. To narrow a failure, add `--viewport desktop` or `--viewport mobile`.

```sh
set -e
for engine in chromium webkit; do
  npm run smoke:web -- --journeys --browser "$engine" \
    --url http://127.0.0.1:8080 --timeout-ms 30000
done
```

## Expected results

- All four legal pages have a visible heading. A direct visit to the protected
  profile has the CI API origin in CSP and redirects to sign-in. The email and
  password controls have accessible names. Tab moves focus to the password
  field. Successful login restores the requested profile, including on reload.
- Signing out protects the route again. The second account sees its own
  profile in the same context without the previous email.
- Used and expired invitations produce distinct feedback. An interrupted claim
  shows the retry action. One retry opens the expected event.
- An expired verification link reports an error. A valid link starts
  registration setup. Password reset succeeds once and rejects reuse.
- The runner reports only the scenario, viewport and engine on failure.
  Keep traces, screenshots, browser debug logging and request dumps off.

For a negative control, temporarily redirect `/profile` to `/` at the local
test server. This loses the intended destination and the direct profile
scenario must exit nonzero. Restore the original server and run the matrix
twice. To roll back the added matrix, retain the original Chromium smoke
invocation and its CSP check.
