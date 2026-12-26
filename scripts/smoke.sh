#!/usr/bin/env bash
# Exercise the signed bundle's WebKit resources with an isolated preferences domain.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -r "$work"' EXIT
app="$work/Probe.app"
ditto "dist/Cat Cursor.app" "$app"
plutil -replace CFBundleIdentifier -string "io.github.0xlau.CatCursorProbe.$(uuidgen)" "$app/Contents/Info.plist"
cp Tests/WebKit/Smoke.swift "$work/main.swift"
xcrun swiftc -swift-version 6 "$work/main.swift" Sources/CatCursor/App/{Agent,Settings,CursorFeedback,SystemSurface}.swift \
  Sources/CatCursor/Motion/*.swift -o "$app/Contents/MacOS/CatCursor"
codesign --force --sign - "$app"
"$app/Contents/MacOS/CatCursor" -AppleLanguages "(${LANG_CODE:-en})"
