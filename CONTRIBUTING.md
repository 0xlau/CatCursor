# Contributing to Cat Cursor

Please keep changes focused. For a change to interaction or rendering, describe what the pointer does before and after the change. A short recording on a clean desktop helps. Do not include personal files, signing keys, development certificates or other private material.

## Development

Use macOS 14 or newer and Xcode 26 or newer. The Swift package has no third-party Swift dependencies.

- `Sources/CatCursor/App/` contains the menu bar agent, click-through panel and SwiftUI preferences.
- `Sources/CatCursor/Motion/` handles the drag threshold, speed cap and output volume observation.
- `Resources/` contains the WebKit overlay and its JavaScript bridge.
- `ThirdParty/CatCursor/` holds the original animation modules. Keep them unmodified and check [the notices](THIRD_PARTY_NOTICES.md) before proposing changes.
- `Assets/` contains the layered Icon Composer project and English and Chinese strings.
- `Tests/` covers pointer motion and rendering.
- `scripts/` builds, verifies and packages the app.

Run `swift test`, `node Tests/WebKit/TestOverlay.cjs` (Node 22+) and `./scripts/build.sh`. Quit any running copy of Cat Cursor first so only the test app controls the pointer. In a graphical macOS session, run `./scripts/smoke.sh` to test the panel and live rendering. Use `LANG_CODE=zh-Hans ./scripts/smoke.sh` for Chinese. The smoke test uses an isolated app bundle and settings domain. Launch the packaged app with `open "dist/Cat Cursor.app" --args --settings`. If you use Xcode, open Package.swift for editing. The bundle script is required to assemble the resources.

## Manual checks

1. Switch coats, change the three sliders and reopen Settings. Confirm the values persist.
2. With **System pointer** selected, move across a display at minimum speed, then repeat at maximum speed. The first setting should show a chase.
3. Drag an empty window. The midpoint of the front paws should follow the grab point while the back legs move. Test a direction change and a drop on another display.
4. Try clicking and scrolling in the app beneath the cat. Check idle, sleep, wake, Reduce Motion and the menu bar during a Space switch.
5. Select **Black dot** and enable idle hiding. Stop for a second, then try a small nudge and a fast move. Check text selection and resize handles with pointer feedback on and off.
6. Quit while the pointer is hidden. Confirm the arrow returns.

## Releasing

Update `VERSION` and `docs/release.md` together. Run `./scripts/package.sh` and check both archives. After the main branch passes, push a new annotated tag matching `v$(cat VERSION)`. Never reuse a published version tag.

The standard macOS 26 Intel runner builds both CPU slices. **Actions → macOS → Run workflow** adds an optional Apple silicon compatibility run with Xcode 27. Local builds, branches and pull requests use ad hoc signatures. Only a pushed version tag for the current main commit can start the official signing job.

### Release credentials

The upstream repository restricts the `personal-developer-id` GitHub environment to tags matching `v*`. Only the signing step receives its secrets. The signing job has read-only repository access. The separate publishing job has write permission but no Apple credentials.

- `PERSONAL_CERT_P12` and `PERSONAL_CERT_PASSWORD` hold the base64-encoded, password-protected PKCS#12 identity and its password.
- `PERSONAL_NOTARY_KEY`, `PERSONAL_NOTARY_KEY_ID` and `PERSONAL_NOTARY_ISSUER` hold the base64-encoded App Store Connect API key and its identifiers.

Only use the personal Developer ID Application identity for team `ZK7D6M3F8L`. The workflow checks the issuer fingerprint, imports a single identity into a temporary keychain, verifies both slices and requests Apple notarization for the app and DMG separately. A certificate renewal must keep the same team and subject. Never commit credentials or use an organization identity as a fallback.

Run `CHECK_GATEKEEPER=1 scripts/verify-distribution.sh /path/to/release-files` on a Mac to verify the signed, stapled archives for the checked-out version. Local development packages are expected to fail this release-only check.
