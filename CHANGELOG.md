# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Add account-free group RSVP pages and owner review with sharing disabled by default (#278).
- Show a private-data-free offline launch page and defer worker updates until open tabs close (#276).
- Offer verified password linking for web provider accounts behind a disabled-by-default build flag (#274).

### Fixed

- Validate web sessions before showing private pages, keep recovery hints through outages and invalidate stale tabs after account changes (#274).

### Changed

- Require explicit opt-in for web reminders. The new web worker suppresses legacy payloads. Coordinate activation with the backend v1 contract (#279).
- Keep the existing web app identity, support landscape launch and offer optional installation in Profile after creating or joining an event (#275).
- Compress static web assets and keep the sign-in form independent of Apple and Firebase startup (#272).

## [0.10.0] - 2026-12-28

### Added

- Register push devices with Firebase Installation IDs (FID direct-send): platform opt-ins (AndroidManifest meta-data, iOS Info.plist) and migration of the push service to `register()`/`onRegistered` (#268).

### Changed

- Bump pub dependencies: firebase_core 5 and firebase_messaging 17 with iOS SPM and analyzer fixes (#267).
- Bump subosito/flutter-action from 2.23.0 to 2.24.0 (#265), playwright from 1.66.0 to 1.66.1 (#263) and nginx from 1.30.8-alpine to 1.30.9-alpine (#264).
- Align the OpenAPI snapshot with backend v0.7.0 (#268, #271).

## [0.9.7] - 2026-12-18

### Security

- Raise the BusyBox security floor to 1.37.0-r35 for busybox, busybox-binsh and ssl_client in the web runtime image, tracking newer Alpine revisions of the same branch instead of exact pins that Alpine replaces in place.
- Restore CodeQL security analysis for the Flutter native code with an advanced Frontend CI configuration covering Actions, C/C++, JavaScript/TypeScript, Python, Ruby, Java/Kotlin and Swift, including explicit compilation of the iOS entry point, both XCTest targets and the macOS runner, with a check that all five Swift sources reach the CodeQL source archive.

### Changed

- Align the OpenAPI snapshot with backend v0.6.5.

## [0.9.6] - 2026-12-15

### Changed

- Update material_ui, http, cupertino_http, sentry_flutter and go_router while retaining Firebase versions compatible with Google Sign-In on iOS.
- Update Playwright to 1.66.0 for browser tests.
- Align the OpenAPI snapshot with backend v0.6.4.

## [0.9.5] - 2026-12-07

### Security

- Update BusyBox and its companion packages to 1.37.0-r32 for CVE-2026-140044.
- Update the OpenSSL libraries to 3.5.10-r0 for CVE-2026-107494 and CVE-2026-124709.
- Update libxml2 to 2.13.9-r5 to address the remaining fixable HIGH findings in the web runtime.

## [0.9.4] - 2026-12-07

### Security

- Refresh the pinned Nginx stable runtime to 1.30.8 on Alpine.

### Dependencies

- Build with Flutter 3.50.0 and Dart 3.14.
- Update compatible application dependencies, including GoRouter, Flutter SVG, local notifications and Sentry.
- Retain Firebase Core 4.15.2 and Messaging 16.7.1 for compatibility with Google Sign-In on iOS.

### Build

- Adopt the Android Gradle plugin's built-in Kotlin support and Swift Package Manager for iOS dependencies.

## [0.9.3] - 2026-11-02

### Fixed

- Update local notifications to 22.3.3 to correct repeating Android notifications across daylight saving time changes.
- Update GoRouter to 18.1.2 to preserve web text-field focus when an autocomplete overlay opens inside a shell route.
- Update Flutter SVG to 2.3.2, including alpha-mask support and proper rejection of unsuccessful HTTP responses.

### Dependencies

- Refresh the pinned Nginx 1.30.6 stable image while preserving the reviewed Alpine security patches.
- Retain Firebase Core 4.15.2 and Messaging 16.7.1 for compatibility with the official Google Sign-In iOS plugin.

## [0.9.2] - 2026-10-28

### Security

- Refresh the pinned Nginx 1.30.6 stable runtime and patch Brotli, curl and libcurl packages.

### Dependencies

- Update Google Fonts, GoRouter, web and OpenSpec.
- Update Firebase Core to 4.15.2 and Messaging to 16.7.1 while retaining compatibility with the official Google Sign-In iOS plugin.

## [0.9.1] - 2026-10-21

### Dependencies

- Build with Flutter 3.47.7 and its bundled Dart SDK; update compatible application dependencies and repository tooling.
- Align Android builds with Gradle 9.8.2, AGP 9.4.1, Kotlin 2.4.21 and Google Services 4.5.0; use Temurin Java 25 LTS for build tools while retaining Java/Kotlin 17 Android compilation targets.
- Serve the web build with the maintained Nginx 1.30 stable branch while preserving the pinned Alpine security fixes.

### Fixed

- Keep native users connected after their 24-hour access expires by securely persisting and automatically rotating refresh credentials before API requests. Concurrent calls share one renewal, and uploads or mutations are sent once.
- Preserve saved sessions during network and temporary server failures; prevent a late renewal response from restoring a logged-out or superseded account.
- Apply persistent sessions to password, registration, Google and Apple login, and revoke the device refresh session on logout. This requires backend 0.6.0 or newer; already-expired legacy sessions need one final login.
- Give Gradle enough heap to transform Flutter Android engine artifacts and bound worker concurrency on CI runners.

## [0.9.0] - 2026-10-16

### Added

- Open native Apple and Android calendar editors from an event schedule, with Google Calendar drafts and ICS export for other calendars, without requesting calendar read/write access.

### Fixed

- Keep the event list visible when deletion and realtime removal race during the editor transition.

## [0.8.0] - 2026-10-13

### Dependencies

- Update compatible image picker, shared preferences, URL launcher and Playwright dependencies.

### Fixed

- Retry superseded needs, contribution and poll reads without showing false loading errors or restoring outdated snapshots; preserve session and route cancellation guards.

### Changed

- Expand behavior tests and enforce 70% Dart VM application coverage, 80% for critical groups and changed executable lines; add GitHub-native coverage reports and isolated browser adapter checks.

- Reuse session-scoped event resources across module navigation, share concurrent reads and load only the active module; preserve server-backed access checks, realtime invalidation and content during refresh failures.

## [0.7.0] - 2026-10-12

### Fixed

- Keep event and module loading/error screens in the shared themed layout instead of briefly showing the legacy Fiestaaa app bar; preserve inline back navigation and accessible placeholders.

- Strengthen semantic text/control contrasts, unselected navigation labels and public navigation touch targets; keep modal and authentication headings readable at enlarged text sizes.
- Enable Android predictive back with existing form-exit protection.

### Changed

- Simplify friend requests into received/sent lists and harmonize ticket/scanner screens with focused QR presentation, expandable details and separate camera/result areas.
- Align provider login presentation with official Google resources and the Apple sign-in control; retain the shared app identity elsewhere.

## [0.6.0] - 2026-10-11

### Added

- Offer Google Maps, Waze and OpenStreetMap when tapping an event address, with Apple Maps on Apple platforms and web; support address-only events without saved coordinates.

### Changed

- Harmonize all screens around the violet/cyan Manrope theme, shared headers, forms, buttons and accessible loading, error and empty states.
- Simplify the event home and overview, with three main destinations and dedicated routes for event modules.
- Separate organizer needs from personal brings and clarify contributions, poll voting/results, carpool seats, expense balances and participant response groups.
- Reorganize profile, safety/reporting and account recovery with clearer actions and translated feedback.
- Add subtle entrance animations while respecting reduced-motion accessibility preferences.
- Adopt pinned OpenSpec tooling and presentation contracts with strict CI validation.

### Fixed

- Prevent stale unauthorized requests from an old native login from invalidating a newer session, and serialize session cleanup before saving new credentials.
- Refresh open carpool modules promptly after realtime updates.
- Preserve draft creation, edit exit protection, readable enlarged text and usable back navigation during network interruptions.

## [0.5.0] - 2026-10-09

### Changed

- Use native iOS and Android networking for API requests, profile photos and realtime connections, preserving browser networking on web.

- Replace bundled music provider logos with a standard music-note icon while preserving provider names and external playlist links.

- Display crowdfunding provider initials locally without automatically requesting Google favicon images.

- Show address-search provider attribution and privacy guidance, with translated capacity and provider errors.

- Complete bilingual beta privacy, hosting, support and deletion notices with verified provider settings and owner-confirmed case handling.

### Fixed

- Keep the Android native connection pool alive across disposable API and image clients, preventing TLS shutdown errors from hiding successfully downloaded profile photos.

- Preserve spaces and cursor position while typing multi-word event searches.

- Allow explicit iOS-only web associations while retaining Play certificate requirements for both-platform builds.

- Return to the events list from directly opened events and wait for invitation acceptance before connecting to participant realtime updates.

- Reload direct event screens when a notification changes the destination event.

- Show a localized explanation when an invitation link has already been used, instead of the raw API error.

- Open the event targeted by a notification and retain its destination during sign-in.

- Open the Requests tab when tapping a friendship notification, including when the Friends page is already cached.

- Preserve navigation targets when tapping Android foreground notifications or reopening the app from a local notification.

- Avoid displaying foreground push notifications twice on iOS.

- Show readable camera permission errors above QR scanner decorations and disable unavailable camera controls.

- Localize QR camera errors and explain how to restore camera access after permission denial.

- Reject expired carpool departure times before submission with a clear localized message, preserving the form.

- Detect silent realtime connection loss with bounded ping/pong checks and retry stalled connection requests.
- Keep event loading and failure screens navigable, with localized error and retry controls.

### Added

- Added bilingual public information, password recovery, account deletion with Apple reauthentication, reporting and blocking.
- Added native invitation and recovery links, beta identification and support version details.
- Prepared Android and iOS associations and mandatory distribution signing.

## [0.4.0] - 2026-09-07

### Added
- Added server-backed event search and filters, with criteria retained in the URL.
- Added account-scoped local creation drafts, shared form sections and unsaved-change protection.
- Added adaptive navigation and a personal event summary for invitations, contributions and unanswered polls.

### Changed
- Improved event cards, loading and empty states, localization, dark-theme contrast and accessibility.
- Bundled Manrope and added Linux/macOS visual references across responsive layouts.

### Fixed
- Preserved event cards and invitation counts after refresh failures, restored loaded pages and ignored stale search responses.
- Resynchronized screens when realtime connections recover.
- Enforced a total HTTP response deadline, including response body reads.

## [0.3.2] - 2026-09-05

### Fixed
- Aligned the dependency lockfile with the pinned Flutter SDK.
- Updated Android build tooling and compile SDK to support flutter_secure_storage 11.
- Made web smoke checks wait for Flutter's first painted frame and honor the configured timeout.

### Dependencies
- Updated Flutter dependencies, including secure storage, Firebase, GoRouter, Sentry and Apple sign-in.
- Updated Playwright, the Nginx container image, and CI actions.

## [0.3.1] - 2026-07-31

### Changed
- Enforced a public HTTPS API origin when building the production web image.
- Simplified the Google Identity Services popup flow to rely on its explicit
  error callback and exchange the access token only through the backend.

### Fixed
- Prevented production authentication requests and Content Security Policy
  directives from targeting loopback addresses such as `localhost`.

## [0.3.0] - 2026-07-29

### Added
- Added full backend OpenAPI snapshot validation for frontend contract changes.
- Added stable invitation identifier support with a temporary email fallback
  for compatibility with older backend responses.

### Changed
- Centralized and deduplicated expired-session handling across the application.
- Moved tab and event navigation to explicit GoRouter routes and mounted event
  tabs lazily.
- Stored native sessions atomically with migration from the previous format.
- Sent the selected application locale and actual package version when
  registering push-notification devices.
- Hardened immutable Web asset caching while keeping the application shell
  revalidatable.

### Fixed
- Prevented stale asynchronous refresh responses from replacing newer state.
- Redirected safely after event deletion or access loss and avoided duplicate
  navigation after concurrent unauthorized responses.

### Dependencies
- Updated Flutter and Playwright dependencies, Nginx, Java setup, and GitHub
  Actions pins.

## [0.2.1] - 2026-07-13

### Added
- Added a pinned backend OpenAPI contract check so incompatible API changes
  require an explicit frontend review.
- Added direct data-layer coverage for profile, QR check-in, and carpool flows.

### Changed
- Derived the client-version header from application package metadata instead
  of a hard-coded version.
- Raised the enforced frontend line-coverage floor to 22 percent.

### Fixed
- Redirected malformed event deep links safely instead of throwing during route
  construction.
- Localized API and transport errors consistently without displaying raw
  backend messages.

### Dependencies
- Updated Flutter packages and the Docker, Java, and Buildx GitHub Actions.

## [0.2.0] - 2026-07-01

### Added
- Added timezone-aware event creation and editing with a searchable IANA
  timezone selector.
- Added an event trash screen with purge dates and owner restore actions.
- Added declarative deep links for authentication, events, invitations,
  friends, profile, carpools, expenses, and trash.
- Added progressive pagination support across large lists.

### Changed
- Centralized HTTP behavior in a shared client with typed errors, a 15-second
  timeout, client-version headers, and global unauthorized-session handling.
- Moved friends, event detail, expenses, carpools, and QR state out of widgets
  into injectable feature controllers.
- Raised enforced Flutter test coverage to 20 percent.
- Localized dates, times, EUR amounts, and timezone errors in French and
  English.

### Fixed
- Aligned Docker build-time application and API origins with the generated
  Content Security Policy and smoke tests.
- Made event status calculations use canonical instants across device
  timezones and daylight saving transitions.
- Preserved share and verification tokens across network failures while
  removing sensitive values immediately from browser URLs.
- Routed push intents and legacy query parameters through the declarative
  navigator.

### Dependencies
- Removed unused UI and permission packages, moved launcher icon tooling to
  development dependencies, and updated Playwright.

## [0.1.3] - 2026-06-24

### Dependencies
- *(deps)* Bump actions/checkout from 6.0.3 to 7.0.0.
- *(deps-dev)* Bump playwright from 1.60.0 to 1.61.0 in the npm-dependencies group.
- *(deps)* Bump nginx from 1.31.1-alpine to 1.31.2-alpine.
- *(deps)* Bump actions/setup-java from 5.2.0 to 5.3.0.
- *(deps)* Bump the pub-dependencies group with 2 updates.

### Fixed
- *(auth)* Request bearer token responses on native clients (#115).

### Internal
- Clear native session fallback on logout (#116).

## [0.1.2] - 2026-06-20

### Added
- Extended web smoke coverage across desktop and mobile viewport sizes.

### Fixed
- Hardened frontend API error parsing for malformed or unexpected response
  bodies.

## [0.1.1] - 2026-06-17

### Added
- Added realtime reconnect backoff for more resilient live updates.
- Added frontend coverage reporting to CI.

### Changed
- Switched frontend API URL construction to the shared URI builder.
- Improved frontend maintenance checks and CI coverage paths.
- Updated frontend dependencies, CI actions, and Flutter notification packages.

### Fixed
- Fixed Firebase Messaging handling on unsupported browsers.
- Fixed Firebase environment documentation.
- Logged ignored logout cleanup errors for better diagnostics.

## [0.1.0] - 2026-06-05

Initial public-readiness baseline for the Fiestaaa frontend.

### Added
- Added brand/assets, code of conduct, support, and governance policies for
  public contribution readiness.
- Added a full authentication flow with persisted sessions, login, registration, email verification, registration completion, logout, and share-link handling at app startup.
- Added Google and Apple OAuth flows when runtime configuration is provided.
- Added startup handling for email-verification links, share links, and notification intents.
- Added primary app pages for the home screen, event list, event detail, event creation, and event editing.
- Added event creation/editing support for dates, optional end dates, address suggestions, invitation deadlines, feature toggles, playlist links, and payment settings.
- Added frontend support for event features including carpools, polls, item lists, shared playlists, payment links, shared expenses, and ticketing.
- Added invitation flows for personal invitations, invitation responses, event-level invitation management, guest share links, and friend-backed invite screens.
- Added friend flows for search, friend requests, accept/decline actions, friend listing, and removal.
- Added carpool flows for creation, listing, editing, joining, leaving, seat tracking, and deep links to Google Maps and Apple Maps.
- Added event item flows with scope filters, catalog items, custom items, reservations, and contribution tracking.
- Added poll flows with creation, voting, listing, and deletion.
- Added shared expense flows with creation, listing, balance summaries, and settlement suggestions.
- Added QR flows with a personal QR page, owner scanner, scan result displays, and check-in statistics.
- Added profile management with handle updates, avatar upload, and account-related actions.
- Added web/mobile push notification support and device registration, refresh, and revocation flows.
- Added Firebase web service-worker generation from environment configuration.
- Added localization support through `flutter gen-l10n` and English/French app strings.
- Added a shared app theme and responsive page layouts for mobile and desktop web.
- Added production web Docker/Nginx build support with cache-safe Flutter entry-point names.
- Added frontend CI jobs for formatting, localization generation, analysis, tests, web container builds, Android compile checks, and unsigned iOS compile checks on non-PR runs.

### Changed
- Changed the app version baseline to `0.1.0` for the first public release.
- Changed `flutter gen-l10n` to be part of the local workflow, CI, mobile build, and Docker build paths.
- Changed the production web build path so it works on a fresh clone just like CI.
- Changed the production Nginx CSP to tighten allowed `connect-src` and `img-src` origins.

### Security
- Removed sensitive URL parameters such as `shareToken` and `verifyEmailToken` after they are processed in the app.
- Hardened external URL guards to reject `localhost`, private IPs, and local-network targets.
- Restricted the production CSP so it no longer allows local origins such as `localhost` or `127.0.0.1`.
- Kept Firebase, OAuth, VAPID, signing, and provisioning values out of tracked files and routed them through local env files or GitHub secrets.
- Added secret scanning, security policy, dependency review, provenance attestation, and public-opening documentation for open-source readiness.
