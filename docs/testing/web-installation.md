# Optional web installation

The previous manifest at `/manifest.json` used `start_url: "."` and no
explicit ID. The resolved start URL and default identity were the origin
root. The new `id`, `scope` and `start_url` explicitly use `/` at the same
origin. Keep the manifest URL and origin stable during upgrades. Never put
invitation values, campaign parameters or account identifiers in these URLs.

The French manifest and initial document use the same description and theme.
Flutter sets the document language to the active locale after startup. The
viewport stays inside the display cutout (`viewport-fit=contain`). Existing
Flutter safe areas still apply. The manifest no longer locks orientation.
The 180 px Apple touch icon is the existing iOS 60 pt @3x icon. Run
`node tool/maskable_icons.mjs` after replacing the two regular web icons to
rebuild the 192 px and 512 px maskable variants.

## Behavior

A successful event creation or invitation claim makes **Install Fiestaaa**
available under **Profile → Preferences** for that browser tab. It never
opens a dialog by itself. A click uses the browser prompt if available,
or shows instructions for the browser menu. iPhone and iPad users get
Safari sharing instructions. Android users get Chrome menu instructions.
All guest and invitation flows stay in the browser.

The tab stores a boolean eligibility flag. Dismissal or successful installation
stores a browser preference on this origin. Neither flag contains account
data. Standalone windows suppress the offer through the display mode or
Safari standalone signal. Storage restrictions disable the optional UI.

## Sanitized validation matrix

Run the [browser journeys](web-journeys.md) on the CI build. The suite
checks the four manifest icons, their dimensions and opacity, the white
mark inside the central 40% radius on both maskable icons, the Apple touch
icon, metadata and identity compatibility. It also checks the invitation
retry and browser Back path, optional installation and dismissal.

| Environment | Coverage | Result |
| --- | --- | --- |
| Playwright Chromium, desktop and mobile | Synthetic prompt, dismissal, standalone display mode, signed-in and signed-out cold launches, landscape mobile viewport | Passed locally |
| Playwright WebKit, desktop and mobile | Browser menu and simulated iPhone help, dismissal, simulated Safari standalone signal, signed-in and signed-out cold launches, landscape mobile viewport | Passed locally |
| Android API 35 emulator, Chrome loopback origin | Original shortcut installed from Chrome, same-origin upgrade, standalone relaunch from the existing icon, single icon, offer hidden | Passed for Chrome WebappActivity shortcut only |
| Physical Android, Chrome over HTTPS | WebAPK installation, same-origin upgrade, relaunch, interaction near display cutouts | Pending |
| Physical iPhone, Safari over HTTPS | Add to Home Screen, same-origin upgrade, relaunch, notch and home indicator | Pending |

Browser emulation cannot verify system installation or physical insets.
No email address, invitation, cookie, proof, device identifier, screenshot
or request dump is needed in this matrix.

## Physical device checks

1. On a dedicated test origin with HTTPS and synthetic accounts, serve the
   previous build. Install once from the browser menu. Count launcher icons.
2. Replace the build at that origin. Open the existing icon without manually
   adding another shortcut. Check standalone display, one icon and no offer.
   Close completely and reopen with a valid session and after logout.
3. In a separate clean browser profile, open a synthetic invitation. Try a
   failed claim and retry successfully. Verify Back returns to the list.
   Check the offer appears only in Profile. Dismiss it and reload.
4. In a clean profile repeat after event creation. Use **Install Fiestaaa**.
   On Android check Chrome installation and distinguish WebAPK from shortcut.
   On iPhone choose Share, Add to Home Screen and Add in Safari. Open the icon.
5. Rotate in both directions. Check navigation, forms and primary actions are
   clear of the camera cutout, home indicator and keyboard. Record platform,
   browser version, install type, icon count and pass/fail only.

## Rollback

Remove the `install.js` script reference from the web entry document and
rebuild. The Flutter adapter treats a missing installer as unavailable.
Retain the root manifest identity, icons, app entry points and deep links.
