#!/usr/bin/env bash
# Only the protected tag job can provide these secrets. Never enable shell tracing.
set -euo pipefail
set +x
umask 077
cd "$(dirname "$0")/.."
[[ "${RUNNER_ENVIRONMENT:-}" == github-hosted && "${RUNNER_OS:-}" == macOS ]]
[[ "${GITHUB_REPOSITORY:-}" == '0xlau/CatCursor' && "${GITHUB_EVENT_NAME:-}" == push ]]
[[ "${GITHUB_REF:-}" == "refs/tags/v$(cat VERSION)" ]]
: "${PERSONAL_CERT_P12:?Missing personal signing certificate}"
: "${PERSONAL_CERT_PASSWORD:?Missing PKCS12 password}"
: "${PERSONAL_NOTARY_KEY:?Missing private API key}"
: "${PERSONAL_NOTARY_KEY_ID:?Missing API key ID}"
: "${PERSONAL_NOTARY_ISSUER:?Missing API issuer}"
# Reject an accidental change of the personal App Store Connect issuer.
issuer_hash=$(printf '%s' "$PERSONAL_NOTARY_ISSUER" | shasum -a 256 | cut -d ' ' -f 1)
[[ "$issuer_hash" == '442ddd6f3a47dbdd6f5a649b5756ba9b15887162e976016f472d708a833f52c6' ]] || { echo 'Unexpected notary issuer' >&2; exit 1; }
[[ "$PERSONAL_NOTARY_KEY_ID" =~ ^[A-Z0-9]{10}$ ]]
identity='Developer ID Application: PEIQIANG LIU (ZK7D6M3F8L)'
temp=$(mktemp -d "${RUNNER_TEMP:?}/catcursor.XXXXXXXX")
kc="$temp/signing.keychain-db"
# Save and restore the ephemeral runner's list. No login keychain is used for signing.
original=()
while IFS= read -r path; do
  [[ -z "$path" ]] || original+=("$path")
done < <(security list-keychains -d user | sed -E 's/^[[:space:]]*"//;s/"$//')
cleanup() {
  if (( ${#original[@]} > 0 )); then
    security list-keychains -d user -s "${original[@]}" >/dev/null 2>&1 || true
  fi
  security delete-keychain "$kc" >/dev/null 2>&1 || true
  rm -r "$temp"
}
trap cleanup EXIT
kcpass=$(openssl rand -hex 32)
security create-keychain -p "$kcpass" "$kc"
security set-keychain-settings -lut 5400 "$kc"
security unlock-keychain -p "$kcpass" "$kc"
security list-keychains -d user -s "$kc"
printf '%s' "$PERSONAL_CERT_P12" | /usr/bin/base64 -D > "$temp/id.p12"
printf '%s' "$PERSONAL_NOTARY_KEY" | /usr/bin/base64 -D > "$temp/key.p8"
unset PERSONAL_CERT_P12 PERSONAL_NOTARY_KEY
security import "$temp/id.p12" -k "$kc" -f pkcs12 -P "$PERSONAL_CERT_PASSWORD" -T /usr/bin/codesign >/dev/null
unset PERSONAL_CERT_PASSWORD
rm "$temp/id.p12"
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$kcpass" "$kc" >/dev/null
security unlock-keychain -p "$kcpass" "$kc"
unset kcpass
ids=$(security find-identity -v -p codesigning "$kc")
[[ "$(grep -c '^[[:space:]]*[0-9]*)' <<<"$ids")" == 1 ]]
grep -Fq "\"$identity\"" <<<"$ids" || { echo 'Unexpected signing identity' >&2; exit 1; }

# Resolve only the exact verified CN to a full certificate hash. This also
# handles imported keys whose keychain label differs from their certificate CN.
fingerprint=$(awk -F '"' -v expected="$identity" '$2 == expected {print $1}' <<<"$ids" | awk '{print $2}')
[[ "$fingerprint" =~ ^[[:xdigit:]]{40}$ ]] || { echo 'No unique personal identity' >&2; exit 1; }
security find-identity -v -p codesigning | grep -F "$fingerprint" || {
  echo 'Personal identity is missing from the runner keychain search list' >&2
  exit 1
}

notarize() {
  local file=$1 status
  xcrun notarytool submit "$file" --key "$temp/key.p8" --key-id "$PERSONAL_NOTARY_KEY_ID" \
    --issuer "$PERSONAL_NOTARY_ISSUER" --wait --timeout 30m --output-format json > "$temp/result.json"
  status=$(jq -r .status "$temp/result.json")
  jq '{id,status}' "$temp/result.json"
  [[ "$status" == Accepted ]] || { echo 'Apple did not accept this submission.' >&2; exit 1; }
}

app="dist/Cat Cursor.app"
base=dist/CatCursor-macOS-universal
[[ "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" == "$(cat VERSION)" ]]
codesign --force --sign "$fingerprint" --options runtime --timestamp "$app"
scripts/verify-identity.sh "$app"
ditto -c -k --keepParent "$app" "$temp/CatCursor.zip"
notarize "$temp/CatCursor.zip"
xcrun stapler staple "$app"
xcrun stapler validate "$app"
scripts/verify-identity.sh "$app"
ditto -c -k --keepParent --sequesterRsrc "$app" "$base.zip"
mkdir "$temp/image"
ditto "$app" "$temp/image/Cat Cursor.app"
ln -s /Applications "$temp/image/Applications"
hdiutil create -quiet -ov -format UDZO -fs HFS+ -volname "Cat Cursor" \
  -srcfolder "$temp/image" "$base.dmg"
codesign --force --sign "$fingerprint" --timestamp "$base.dmg"
scripts/verify-identity.sh "$base.dmg"
notarize "$base.dmg"
xcrun stapler staple "$base.dmg"
xcrun stapler validate "$base.dmg"
(cd dist && shasum -a 256 CatCursor-macOS-universal.dmg CatCursor-macOS-universal.zip > SHA256SUMS)
