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

> **Starting with v1.0.2**, the official DMG and the app in both downloads are signed by **PEIQIANG LIU** (Developer ID team `ZK7D6M3F8L`) and notarized by Apple. The original v1.0.0 used an ad hoc signature. Local development builds are still ad hoc signed.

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

<img align="right" width="340" alt="Pointer style, dot size, follow speed and idle settings" src="docs/images/pointer-settings.png">

Open **cat face → Settings…** to choose a coat and switch between **System pointer** and **Black dot**. The menu also lets you switch the dot on or off, pause the cat or quit.

**Try a chase.** Move **Max follow speed** to the left and flick the pointer. During a drag, the front paws stay at the grab point. Release to resume the chase.

**Try a catch.** With the dot and idle hiding on, stop for a second. The cat pins the dot, scoops it under its paws and falls asleep. Nudge the mouse for a sleepy glance or move quickly to start another chase.

Turn off **Pointer feedback** for a plain dot. Turn off idle hiding to keep either pointer visible.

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
| Leave the pointer still, then move | Curls up, then looks for the pointer or runs after it |

**Privacy.** Both cats and their animations are bundled for offline use. The app observes pointer position, button state, scrolling, app launches and output volume changes. To recognize cursor shapes, Mission Control and system prompts, it checks the current cursor image and window metadata (owner, layer and bounds) locally. It does not read window titles, capture the screen, inspect dragged files, record audio, collect typed text or send usage analytics. It can temporarily show the system pointer over its own controls. Other apps and macOS can override cursor hiding.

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
- [x] Developer ID signing and notarization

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
