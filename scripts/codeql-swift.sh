#!/usr/bin/env bash
# Compile the native iOS entry point and both XCTest targets directly. Flutter
# launches Xcode through a wrapper that can drop CodeQL tracing on macOS.
set -euo pipefail

engine="$FLUTTER_ROOT/bin/cache/artifacts/engine"
ios_framework="$engine/ios-release/Flutter.xcframework/ios-arm64"
mac_framework="$engine/darwin-x64/FlutterMacOS.xcframework/macos-arm64_x86_64"
frontend="$(xcrun --find swift-frontend)"
ios_sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
mac_sdk="$(xcrun --sdk macosx --show-sdk-path)"

"$frontend" -frontend -c -parse-as-library -module-name Runner -target arm64-apple-ios15.0 \
  -sdk "$ios_sdk" -F "$ios_framework" -import-objc-header ios/Runner/Runner-Bridging-Header.h \
  -o "$RUNNER_TEMP/Runner.o" ios/Runner/*.swift

compile_tests() {
  local platform="$1" sdk="$2" target="$3" framework="$4"
  local developer
  developer="$(dirname "$(dirname "$sdk")")"
  "$frontend" -frontend -c -module-name RunnerTests -target "$target" -sdk "$sdk" \
    -F "$framework" -F "$developer/Library/Frameworks" -I "$developer/usr/lib" \
    -o "$RUNNER_TEMP/$platform-tests.o" "$platform"/RunnerTests/*.swift
}

compile_tests ios "$ios_sdk" arm64-apple-ios15.0 "$ios_framework"
compile_tests macos "$mac_sdk" arm64-apple-macosx12.0 "$mac_framework"
