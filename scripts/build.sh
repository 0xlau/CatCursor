#!/usr/bin/env bash
# Build both macOS slices on either CPU. Requires full Xcode 26 or newer.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(cat VERSION)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Invalid VERSION"; exit 1; }
work="$(mktemp -d)"
trap 'rm -r "$work"' EXIT
app="$work/Cat Cursor.app"
resources="$app/Contents/Resources"
mkdir -p "$resources" "$app/Contents/MacOS" dist
for arch in arm64 x86_64; do
  xcrun swiftc -swift-version 6 -O -whole-module-optimization -parse-as-library \
    -target "$arch-apple-macos14.0" -module-name CatCursor \
    Sources/CatCursor/*/*.swift -o "$work/CatCursor-$arch"
done
xcrun lipo -create "$work/CatCursor-arm64" "$work/CatCursor-x86_64" \
  -output "$app/Contents/MacOS/CatCursor"
xcrun actool Assets/CatCursor.icon --compile "$resources" --app-icon CatCursor \
  --platform macosx --target-device mac --minimum-deployment-target 14.0 \
  --output-partial-info-plist "$work/asset-info.plist" --output-format human-readable-text
cp -R Assets/*.lproj "$resources/"
cp Resources/overlay.html Resources/overlay.js "$resources/"
(cd ThirdParty/CatCursor && shasum -a 256 -c SHA256SUMS)
cp ThirdParty/CatCursor/{pose,rig,clips,controller}.js "$resources/"
cp Resources/Portraits/{black,orange}.png "$resources/"
cp THIRD_PARTY_NOTICES.md "$resources/"
cp LICENSE "$resources/LICENSE.txt"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>CatCursor</string>
  <key>CFBundleIdentifier</key><string>io.github.0xlau.CatCursor</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>Cat Cursor</string>
  <key>CFBundleDisplayName</key><string>Cat Cursor</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconName</key><string>CatCursor</string>
  <key>CFBundleIconFile</key><string>CatCursor</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>© 2026 Cat Cursor contributors</string>
</dict></plist>
PLIST
plutil -lint "$app/Contents/Info.plist" "$resources"/*.lproj/Localizable.strings
case "${SIGN_MODE:-development}" in
  development) codesign --force --sign - --timestamp=none "$app" ;;
  personal)
    identity='Developer ID Application: PEIQIANG LIU (ZK7D6M3F8L)'
    flags=(--force --options runtime --timestamp --sign "$identity")
    if [[ -n "${SIGNING_KEYCHAIN:-}" ]]; then flags+=(--keychain "$SIGNING_KEYCHAIN"); fi
    codesign "${flags[@]}" "$app"
    scripts/verify-identity.sh "$app"
    ;;
  *) echo "Unsupported signing mode" >&2; exit 1 ;;
esac
scripts/verify.sh "$app"
if [[ -e 'dist/Cat Cursor.app' ]]; then
  mv 'dist/Cat Cursor.app' "$work/previous.app"
fi
mv "$app" dist/
echo "Built dist/Cat Cursor.app ($version)"
