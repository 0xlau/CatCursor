#!/usr/bin/env bash
# Check the entire chain and the personal team, including both slices of a universal app.
set -euo pipefail
target=${1:?Pass an app or a disk image}
authority='Developer ID Application: PEIQIANG LIU (ZK7D6M3F8L)'
codesign --verify --deep --strict --verbose=2 "$target"
check_signature() {
  local details
  details=$(codesign --display --verbose=4 "$@" "$target" 2>&1)
  grep -Fx "Authority=$authority" <<<"$details"
  grep -Fx 'TeamIdentifier=ZK7D6M3F8L' <<<"$details"
  grep -Fx 'Authority=Developer ID Certification Authority' <<<"$details"
  grep -Fx 'Authority=Apple Root CA' <<<"$details"
  grep -E '^Timestamp=.+' <<<"$details"
  if [[ "$target" == *.app ]]; then
    grep -E '^CodeDirectory .*flags=.*runtime' <<<"$details"
    grep -Fx 'Identifier=io.github.0xlau.CatCursor' <<<"$details"
  fi
}
if [[ "$target" == *.app ]]; then
  for arch in arm64 x86_64; do check_signature --architecture "$arch"; done
else
  check_signature
fi
