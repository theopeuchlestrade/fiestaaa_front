# Web reminders

## Activation and rollback

**Shipping this worker changes web delivery even with enrollment disabled.**
Legacy notification payloads cannot prove which session owns a message.
The updated worker suppresses them before SDK auto-display, including for
previously subscribed browsers. Existing legacy subscriptions can be removed
in Profile. Explain the interruption to web testers and coordinate the API,
worker and opt-in UI before rollout. Email invitations and mobile delivery
are independent.

1. Prepare the backend v1 migration and transport and verify the backend
   gate `FIESTAAA_WEB_PUSH_V1_ENABLED`. With the gate off or no transport,
   a v1 enrollment can return 503. Do not retry as a legacy registration.
2. Build the web image with the public VAPID key and
   `--build-arg FIESTAAA_WEB_PUSH_ENABLED=true` only for an approved cohort.
   The default is false. Use **Profile → Preferences → Web reminders** to
   enable. Check iPhone Home Screen guidance before attempting a prompt.
3. Disable new enrollments by rebuilding with the frontend flag false.
   Already bound browsers keep their receipt listener and can opt out.
   To stop v1 delivery also use the backend gate. Keep the safe worker
   available. Reverting to a worker that auto-displays unbound messages
   can expose a previous account's content.

## Ownership and privacy

FlutterFire loads the modular JS SDK pinned by `firebase_core_web` (13.4.0).
The messaging worker loads matching compat scripts. Pass the explicit
`/firebase-cloud-messaging-push-scope` registration to the modular
`register` function with VAPID. The FlutterFire script-path option alone
would register at the root and could replace the [offline worker](offline.md).
The native plugin and its local alerts retain their existing path.

Before server confirmation, the receiver is inactive. A successful response
binds a random UUIDv4 to the current session generation and expiry. The SDK
owns its installation storage. Application code keeps installation identifiers
in memory only, uses the same binding for refresh and never prints payloads,
identifiers or endpoint bodies. A 403 conflict can survive SDK unregistration.
Use the original account to remove reminders or a separate browser profile.
Never transfer ownership automatically.

A single shared IndexedDB record contains the binding, opaque generation,
salted account digest, expiry, last 128 delivery IDs and at most one pending
click. A click has a 60-second validity window. Only the v1 allowlist in
[the shared fixture](../../tool/push/web-push-v1.json) can enter that flow.
No full URL, free-form alert body or invitation credential is accepted.
An atomic claim selects one foreground tab or the background worker. Clicks
focus an app tab or open the same-origin root with a single-use random
fragment. The page strips the fragment before Flutter starts. It verifies
the cookie through `/me` and checks event access without using the event
cache. Revoked event access falls back to the events list. An identity
mismatch or expired session stops navigation.

Logout invalidates callbacks and removes the worker binding first. Revoke
waits for pending enrollment, runs before server logout and has a four-second
budget so an unavailable provider cannot prevent sign-out. Local opt-out
survives remote failure. A retry is offered on the same page. Other tabs
remove only the previous generation. An OS alert may race logout. Its text
is generic, the worker closes matching alerts after presentation if stale,
and clicks check ownership again. Browser-controlled delivery warnings,
permission revocations, storage eviction and OS throttling remain possible.

## Verification

Run the [local synthetic CI image](web-journeys.md) then
`node tool/push/test.mjs http://127.0.0.1:8080`. Chromium uses a real worker
scope and IndexedDB with SDK, display and transport doubles. Browser journeys
separately exercise the Flutter permission button and refusal.

Before activation, test Android Chrome and iPhone Home Screen on an isolated
HTTPS environment with fictional accounts. For foreground, background and
terminated launches record separate counts of provider acceptance, visible
alerts and correct authorized opens. Check a denied prompt, permission removal,
refresh, revoked invitation, a second tab, disabled enrollment, opt-out and an
account switch. A queued notification for the first account must produce no
app-owned alert or navigation for the second. Do not capture provider consoles,
device identifiers, payloads, private URLs or network bodies.
