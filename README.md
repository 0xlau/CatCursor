<a id="readme-top"></a>
<div align="center">
  <img src="docs/images/icon.png" alt="Cat Cursor app icon" width="96" height="96">
  <h1>Cat Cursor</h1>
  <p>A little cat that chases your Mac pointer, catches what you drag, and falls asleep when you stop.</p>
  <p>
    <a href="https://github.com/0xlau/CatCursor/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/0xlau/CatCursor?color=21564d&amp;label=download"></a>
    <a href="https://github.com/0xlau/CatCursor/actions/workflows/macos.yml"><img alt="macOS build" src="https://github.com/0xlau/CatCursor/actions/workflows/macos.yml/badge.svg?branch=main"></a>
    <img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-353535?logo=apple">
    <a href="#license"><img alt="MIT for the macOS app" src="https://img.shields.io/badge/macOS_app-MIT-d79626"></a>
  </p>
  <p>
    <strong><a href="https://github.com/0xlau/CatCursor/releases/latest/download/CatCursor-macOS-universal.dmg">Download for Mac ↓</a></strong>
    · <a href="README.zh-CN.md">简体中文</a>
    · <a href="https://github.com/0xlau/CatCursor/issues/new?template=bug.yml">Report a bug</a>
    · <a href="https://github.com/0xlau/CatCursor/issues/new?template=idea.yml">Suggest a feature</a>
  </p>
  <img src="docs/images/demo.gif" width="880" alt="The orange tabby meows, the black cat chases the pointer and swats at a click.">
</div>

<details>
  <summary>Table of contents</summary>
  <ol>
    <li><a href="#about">About</a></li>
    <li><a href="#getting-started">Getting started</a></li>
    <li><a href="#usage">Usage</a></li>
    <li><a href="#building-from-source">Building from source</a></li>
    <li><a href="#roadmap">Roadmap</a></li>
    <li><a href="#contributing">Contributing</a></li>
    <li><a href="#license">License</a></li>
    <li><a href="#contact">Contact</a></li>
    <li><a href="#acknowledgments">Acknowledgments</a></li>
  </ol>
</details>

## About

Cat Cursor lives in your menu bar. Move slowly to take a walk, flick the pointer across your desktop to start a chase, or drag a window and watch the paws hold on. The transparent overlay lets clicks and drops reach the app underneath.

**Built with** Swift, AppKit, SwiftUI, WebKit and Canvas. The cats and their animation engine are the work of [@bitan_builds](https://x.com/bitan_builds). This independent macOS companion is inspired by the [original Cat cursor playground](https://cat-cursor-xi.vercel.app/#play).

## Getting started

One download works on **Apple silicon and Intel Macs running macOS Sonoma 14 or later**.

1. Download the [DMG](https://github.com/0xlau/CatCursor/releases/latest/download/CatCursor-macOS-universal.dmg) or [ZIP](https://github.com/0xlau/CatCursor/releases/latest/download/CatCursor-macOS-universal.zip).
2. Open the disk image or extract the ZIP. Drag **Cat Cursor.app** to **Applications**.
3. Open **Cat Cursor**. Look for a cat face in the menu bar. There is no Dock window.

> The builds use an ad hoc signature and have not been notarized by Apple. If macOS blocks the app, verify the download and follow [Apple’s guidance on opening apps from an unidentified developer](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac) only if you trust it. You can also build from source.

<details>
<summary>Verify your download</summary>

Save [SHA256SUMS](https://github.com/0xlau/CatCursor/releases/latest/download/SHA256SUMS) beside the file from the same release. For the DMG, run the following in Terminal. Substitute `.zip` for `.dmg` if needed.

```sh
cd ~/Downloads
grep '  CatCursor-macOS-universal[.]dmg$' SHA256SUMS | shasum -a 256 -c -
```

The result should end in `OK`. Checksums verify file integrity, not developer identity.

</details>

## Usage

<img align="right" width="340" alt="Cat Cursor settings with the two cat portraits, three sliders and the pointer switch" src="docs/images/settings.png">

Click the **cat face → Settings…** to pick a coat, adjust the size and gap, or hide the system pointer. Changes are saved automatically.

**Try a chase.** Turn off **Hide system pointer**, drag **Max follow speed** to the left, then move the arrow quickly. Your cat runs to catch up. Move the slider all the way right for instant tracking.

While you drag, the paws stay at the actual grab point. Let go to restore your preferred speed and spacing. To stop the app, choose **Quit** from the cat menu.

<br clear="right">

| Try this | What the cat does |
| --- | --- |
| Move slowly, then quickly | Walks, runs and bounds |
| Click, right-click or middle-click | Swats with one paw or both |
| Hold and drag | Reaches with both front paws and steps with the back legs |
| Scroll | Rolls along with the wheel or trackpad |
| Change output volume | Meows visually on supported audio devices |
| Shake gently or vigorously | Purrs and turns, or spins and tumbles |
| Launch another app | Briefly shows a waiting animation |
| Leave the pointer still, then move | Sits down, naps and wakes up |

**Privacy.** Both cats and their animations are bundled for offline use. The app observes pointer position, button state, scrolling, app launches and output volume changes. It does not inspect dragged files, record audio, collect typed text or send usage analytics. It can temporarily show the system pointer over its own controls. Other apps and macOS can override cursor hiding.

## Building from source

Use a Mac with Xcode 26 or later, Swift 6.2 or later and the Xcode command-line tools.

```sh
git clone https://github.com/0xlau/CatCursor.git
cd CatCursor
swift test
./scripts/build.sh
open "dist/Cat Cursor.app"
```

Run `./scripts/package.sh` to generate the universal DMG, ZIP and checksums in `dist/`. See [CONTRIBUTING.md](CONTRIBUTING.md) for the rendering tests and the [macOS workflow](.github/workflows/macos.yml) for release checks.

## Roadmap

- [x] Click-through tracking, dragging, gestures and two coats
- [x] English and Simplified Chinese settings
- [ ] More accessible high-contrast pointer options
- [ ] Developer ID signing and notarization

## Contributing

Small, focused contributions are welcome. Start with the [development guide](CONTRIBUTING.md) or [open an issue](https://github.com/0xlau/CatCursor/issues).

## License

The macOS integration is available under the [MIT License](LICENSE). The original cat designs and animation engine are redistributed with permission and are not covered by this MIT license. See [third-party notices](THIRD_PARTY_NOTICES.md) for attribution and scope.

## Contact

[0xlau](https://github.com/0xlau) · [Issues and feedback](https://github.com/0xlau/CatCursor/issues) · [Releases](https://github.com/0xlau/CatCursor/releases)

## Acknowledgments

- Thank you to **[@bitan_builds](https://x.com/bitan_builds)** for the cats, their expressive animation and the [playground](https://cat-cursor-xi.vercel.app/#play) that inspired this Mac project.
- README adapted from [Best-README-Template](https://github.com/othneildrew/Best-README-Template) by [@othneildrew](https://github.com/othneildrew).

<p align="right"><a href="#readme-top">Back to top ↑</a></p>
