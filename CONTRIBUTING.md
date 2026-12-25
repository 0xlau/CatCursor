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

Run `swift test`, `node Tests/WebKit/TestOverlay.cjs` (Node 22+) and `./scripts/build.sh`. In a graphical macOS session, run `./scripts/smoke.sh` to test the panel and live rendering. Use `LANG_CODE=zh-Hans ./scripts/smoke.sh` for Chinese. The smoke test uses an isolated app bundle and settings domain. Launch the packaged app with `open "dist/Cat Cursor.app" --args --settings`. If you use Xcode, open Package.swift for editing. The bundle script is required to assemble the resources.

## Manual checks

1. Switch coats, change the three sliders and reopen Settings. Confirm the values persist.
2. With the system arrow visible, move across a display at minimum speed, then repeat at maximum speed. The first setting should show a chase.
3. Drag an empty window. The midpoint of the front paws should follow the grab point while the back legs move. Test a direction change and a drop on another display.
4. Try clicking and scrolling in the app beneath the cat. Check idle, sleep, wake, Reduce Motion and the menu bar during a Space switch.
5. Quit while the pointer is hidden. Confirm the arrow returns.

## Releasing

Update `VERSION` and `docs/release.md` together. Run `./scripts/package.sh` and check both archives. After the main branch passes, push a new annotated tag matching `v$(cat VERSION)`. Never reuse a published version tag.

The standard macOS 26 Intel runner builds both CPU architectures, runs the tests and verifies the Universal 2 archives. Use **Actions → macOS → Run workflow** for an additional Apple silicon build and launch check with Xcode 27. This extra check runs in parallel on a standard GitHub-hosted runner and does not hold up a release when that pool is busy. The release job rechecks both uploaded files against their SHA-256 manifest. Only a version tag can reach the job with release write permission. Pull requests and manual workflow runs cannot publish a release.
