#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=${1:-dist/Cat Cursor.app}
plist="$app/Contents/Info.plist"
binary="$app/Contents/MacOS/CatCursor"
test -x "$binary"
test "$(plutil -extract CFBundleShortVersionString raw "$plist")" = "$(cat VERSION)"
test "$(plutil -extract CFBundleIdentifier raw "$plist")" = io.github.0xlau.CatCursor
test "$(plutil -extract LSUIElement raw "$plist")" = true
test -s "$app/Contents/Resources/Assets.car"
test -s "$app/Contents/Resources/CatCursor.icns"
test -s "$app/Contents/Resources/LICENSE.txt"
test -s "$app/Contents/Resources/THIRD_PARTY_NOTICES.md"
for file in ThirdParty/CatCursor/*.js Resources/Portraits/*.png Resources/overlay.{js,html}; do
  cmp "$file" "$app/Contents/Resources/$(basename "$file")"
done
arches="$(xcrun lipo -archs "$binary")"
echo "Architectures: $arches"
[[ " $arches " == *" arm64 "* && " $arches " == *" x86_64 "* ]]
codesign --verify --deep --strict --verbose=2 "$app"
test "$("$binary" --version)" = "Cat Cursor $(cat VERSION)"
