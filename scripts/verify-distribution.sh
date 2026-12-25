#!/usr/bin/env bash
# Verify exactly the two archives a user would download, including both tickets.
set -euo pipefail
cd "$(dirname "$0")/.."
out=${1:-"$PWD/dist"}
out="$(cd "$out" && pwd)"
base=CatCursor-macOS-universal
image="$out/$base.dmg"
temp=$(mktemp -d)
mounted=false
cleanup() {
  if [[ $mounted == true ]]; then
    hdiutil detach -quiet "$temp/volume" || return 1
  fi
  rm -r "$temp"
}
trap cleanup EXIT
(cd "$out" && shasum -a 256 -c SHA256SUMS)
scripts/verify-identity.sh "$image"
xcrun stapler validate "$image"
hdiutil verify "$image"
mkdir -p "$temp/volume" "$temp/archive"
ditto -x -k "$out/$base.zip" "$temp/archive"
hdiutil attach -quiet -readonly -nobrowse -mountpoint "$temp/volume" "$image"
mounted=true
[[ "$(readlink "$temp/volume/Applications")" == /Applications ]]
for directory in archive volume; do
  app="$temp/$directory/Cat Cursor.app"
  scripts/verify-identity.sh "$app"
  scripts/verify.sh "$app"
  xcrun stapler validate "$app"
  if [[ "${CHECK_GATEKEEPER:-0}" == 1 ]]; then
    spctl --assess --type execute --verbose=4 "$app"
  fi
done
cmp "$temp/volume/Cat Cursor.app/Contents/MacOS/CatCursor" "$temp/archive/Cat Cursor.app/Contents/MacOS/CatCursor"
if [[ "${CHECK_GATEKEEPER:-0}" == 1 ]]; then
  spctl --assess -t open --context context:primary-signature --verbose=4 "$image"
fi
