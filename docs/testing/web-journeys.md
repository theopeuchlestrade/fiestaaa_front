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
CanvasKit comes from the image. Chromium allows the [root worker](offline.md) and
checks the offline launch after logout and [web reminder](web-reminders.md) consent. WebKit blocks worker registration to
exercise the online-only path. These tests cover browser UI and navigation.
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
  --build-arg FIESTAAA_PASSWORD_LINK_ENABLED=true \
  --build-arg FIESTAAA_WEB_PUSH_ENABLED=true \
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
- A tab hint during a network failure and a shared hint during a server
  outage both keep private pages locked. Retry restores the profile only
  after a valid `/me`. A 401 clears both hints. Flutter tests also exercise
  timeouts and malformed responses.
- Signing out protects the route in both tabs. The second account sees its own
  profile in the same context without the previous email.
- Adding a password requires a session-bound proof and the original account ID.
  The fixture revokes the session. A fresh password login returns to the
  same profile and the password method is now enabled.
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


## Rollout and recovery

Web builds default to `FIESTAAA_PASSWORD_LINK_ENABLED=false`. Enable the
Docker build argument only for an approved rollout with the compatible
API and mail delivery available. The API independently enforces its own
runtime flag. Rebuild without the argument to hide the settings flow.
Turning off the server flag blocks new links even in an older browser tab.
Neither action disables existing provider or password login.

A direct provider login must be recent. A Google access token without a
verifiable issuance time can still sign in but cannot authorize a link.
If the provider cannot supply proof or an Apple relay does not forward
the verification code, keep the current method and use Support. Never
send the code or password to support staff. No account is merged by email.

The web client stores only a session hint and opaque tab-coordination
generation for authentication. Cookie validation supplies the account.
On foreground transitions the app checks the cookie again and blocks
writes until that check succeeds. A generation change discards the old
tab's state. Both linking requests additionally bind the expected public
account ID on the server. Legacy endpoints without that precondition
cannot reject a cookie swap occurring after the client's last check.
