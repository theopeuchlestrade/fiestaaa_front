# Native compatibility checks

Branch protection requires the `Frontend CI` check. Every PR runs the
Flutter analysis and tests, security scans, API contract checks and the web
image tests in Chromium and WebKit. The same workflow selects native jobs
separately for PRs and pushes to `main`.

| Event or paths | Android | iOS and macOS |
| --- | --- | --- |
| Web files, Nginx, docs, or a `lib/**/*_web.dart` adapter | Skip | Skip |
| `android/` or `.java-version` | Run | Skip |
| `ios/`, `macos/` or the Swift CodeQL script | Skip | Run |
| Shared Dart code, assets, Flutter metadata, pubspec or native CI configuration | Run | Run |
| Manual dispatch or weekly run at 03:00 UTC on Sunday | Run | Run |
| Git cannot compare the requested revisions | Run | Run |

Mixed changes run every affected platform. Shared Dart code is treated as
relevant to both targets. Keep the `_web.dart` suffix for browser-only
implementations selected through conditional imports. PRs use the base and head
revisions to find the merge base. Pushes compare the previous and current
revision, including file deletions and renames.

`Frontend CI` fails if a required job fails, is cancelled or is skipped.
For each native job, only a successful build or an explicitly unselected
skip satisfies the gate.

## Run on demand

Run **Frontend CI** from GitHub Actions on the relevant branch, or run

```sh
gh workflow run ci.yml --repo theopeuchlestrade/fiestaaa_front --ref main
```

For the selector and gate tests, use
`python3 -m unittest discover -s tool -p test_native_ci.py` from the checkout.
To reproduce a native failure locally, use the Flutter version and synthetic
defines from the corresponding workflow job. Android uses the Java version in
`.java-version`. On macOS with Xcode, use `flutter build ios --release --no-codesign`
with the CI defines. The workflow retains its macOS build and Swift analysis. PRs run the
selected Apple check on macOS Intel. Other events use Apple Silicon on the
first attempt and Intel on a retry. The compiler still targets arm64.

Native checks do not publish artifacts to stores or use store signing
credentials. To restore the previous policy, revert the workflow and selector
changes together through a PR. Keep the required check named `Frontend CI`.
