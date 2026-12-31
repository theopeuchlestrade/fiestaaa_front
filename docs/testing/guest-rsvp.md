# Account-free invitations

## Release controls

Use a web build with `FIESTAAA_GROUP_LINKS_ENABLED=true` (Docker build argument or Dart define) and a compatible API with its own runtime flag of the same name. Both default to false. CI enables the web flag only with synthetic data. Wire the argument into the private release workflow only for an approved rollout. Serve the app and API over HTTPS, allow the web origin to POST JSON and preserve no-store headers through the proxy. The page uses secure-context APIs.

In **Participants → Group replies**, the owner chooses a public label, approves the event date and sets yes capacity and a maximum lifetime. Do not put an address or personal data in the label. The API may shorten the lifetime at the event cutoff. Copy now or show the locally rendered QR. The key cannot be retrieved after refresh. A replacement ends previous access and corrections. Check existing settings after a failed creation before explicitly replacing. Anyone with the link may reply and repeat names. Confirmation or dismissal is final and never adds members. Use personal links to grant access.

To roll back creation, rebuild with the flag off. Owners can still review or revoke. To suspend existing links too, disable the API flag on every instance. Keep the guest page for a generic unavailable message. Revoke any links that should stay invalid before re-enabling. Keep the database migration and the personal invitation routes.

## Reproduce the synthetic checks

Use the CI image built against `https://api.example.test` with its local port bound to IPv4 loopback. Install the pinned Playwright dependencies as in Frontend CI. Run the following from the repository root.

```sh
node tool/guest/test.mjs http://127.0.0.1:8080
flutter test test/features/invitations/group_links_test.dart --dart-define-from-file=.env.ci
```

The browser script intercepts public API calls. Two separate 360 × 740 contexts per engine exercise the same synthetic invitation in English and French. The fixture simulates unavailable access, a dropped receipt, an identical retry, full capacity, a decline and independent corrections. Reload loses all editing rights. Apple and Android associations stay limited to the personal and reset routes. Keep the existing browser journeys for personal claiming, verification and reset in CI.

### Sanitized network summary

Local Chromium and WebKit runs used the generated HTML, generated CSP and a loopback HTTP server. The CI job repeats the test against Nginx. These are fixture observations, with no live account or API. Browser CORS preflights are outside the intercepted application requests.

| Step | Requests observed |
| --- | --- |
| Entry | One GET to `/i` or `/i/`, 200 without redirect, about 13 KB HTML before compression including CSS and JS |
| Missing or truncated fragment | No API calls |
| Valid link | JSON POST to `/group/preview` after the address is reduced to `/i` |
| Deliberate reply or edit | JSON POST to `/group/respond` or `/group/correct` |
| Flutter bootstrap, renderer, fonts, third-party SDKs | Zero requests |

The page has a generic title and preview. It uses no browser storage, credentials or referrer. Link and correction capabilities stay in tab memory until discarded. Reloading or leaving the page loses them. Contact the organizer before submitting again after losing state. Do not collect URLs, QR images, screenshots, HAR files, request bodies, names or browser traces. A messaging service that receives a shared link can see the full fragment. Share only with intended recipients.

## Five-person pilot, pending owner approval

Use one separate organizer, a disposable event, five consenting guests using aliases, a yes limit of two and an isolated HTTPS origin. Give the group no real event information. Run each mobile combination again with the legacy app state reversed. These physical checks are pending. Desktop WebKit and Chromium automation cannot establish mobile app routing.

| Guest | First configuration | Task |
| --- | --- | --- |
| 1 | iPhone Safari, legacy app installed | Scan the organizer QR, use VoiceOver, answer yes and correct the alias once. |
| 2 | Android Chrome, no legacy app | Open a copied link, use TalkBack and answer yes. |
| 3 | iPhone messaging browser, no legacy app | Verify a generic preview and preserved fragment, try yes at capacity, then answer no. |
| 4 | Android messaging browser, legacy app installed | Try a truncated link and the original. Interrupt submission, retry in the same tab, then reload. |
| 5 | Safari or Chrome with a keyboard | Switch language, decline, edit only that response and try the link again after revocation. |

Check that a scan stays on the web, no sign-in is required and each reply is separate. Test personal links, email verification and password reset with and without the legacy app. Verify that a confirmed reply cannot be edited, a dismissed yes frees a place and an expired or revoked link shows only a safe explanation. Stop on private data exposure, wrong routing, duplicate retry or false success. Record only platform, browser, app presence, step and outcome. Revoke the link and remove the disposable event when done.
