#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh
scratch="$(mktemp -d)"
trap 'rm -r "$scratch"' EXIT
mkdir -p "$scratch/image" "$scratch/unpacked"
app='dist/Cat Cursor.app'
base=CatCursor-macOS-universal
ditto -c -k --keepParent --sequesterRsrc "$app" "dist/$base.zip"
ditto -x -k "dist/$base.zip" "$scratch/unpacked"
scripts/verify.sh "$scratch/unpacked/Cat Cursor.app"
ditto "$app" "$scratch/image/Cat Cursor.app"
ln -s /Applications "$scratch/image/Applications"
hdiutil create -quiet -ov -format UDZO -fs HFS+ -volname "Cat Cursor" \
  -srcfolder "$scratch/image" "dist/$base.dmg"
hdiutil verify "dist/$base.dmg"
(cd dist && shasum -a 256 "$base.dmg" "$base.zip" > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
