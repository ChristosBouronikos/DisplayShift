# DisplayShift

**Rearrange your Mac’s displays from the menu bar or with a keyboard shortcut.**

![macOS 13+](https://img.shields.io/badge/platform-macOS%2013%2B-blue)
![Swift](https://img.shields.io/badge/language-Swift-orange)
![SwiftUI + AppKit](https://img.shields.io/badge/UI-SwiftUI%20%2B%20AppKit-blueviolet)
[![GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue.svg)](LICENSE)
![Offline, no telemetry](https://img.shields.io/badge/offline%20%C2%B7%20no%20telemetry-success)

When your MacBook moves from one side of the desk to the other, your pointer should cross screens in the same direction. DisplayShift makes that change a click or a keystroke. Open the menu-bar popover for quick changes, or use the main window from the Dock to see your layout and edit it. [Build from source](#quick-start)

## Features

- **Four presets with automatic centring.** Place one external monitor to the left, right, above, or below your MacBook display. Settings also offers edge alignment.
- **Toggle, swap, or pick a preset directly.** Pick any of the four from the grid or use global shortcuts while another app is active.
- **Live preview and one-step Undo.** See the arrangement macOS is using and restore the layout from before your last change, even if you originally set it in System Settings.
- **A layout editor for multiple monitors.** Arrange several external displays together in the main window, with the primary display anchored.
- **Settings that stay on your Mac.** Pick preferred presets, customise shortcuts, and optionally launch at login through macOS’s `SMAppService`.

## Four arrangements

Side-by-side presets line up the vertical centres. Stacked presets line up the horizontal centres. All four keep the current primary display.

| Orientation | Left or above | Right or below |
| --- | --- | --- |
| Side by side | ![External Left. External monitor to the left of the built-in display.](Docs/img/arrangement-horizontal-left.svg) | ![External Right. External monitor to the right of the built-in display.](Docs/img/arrangement-horizontal-right.svg) |
| Stacked | ![External Above. External monitor above the built-in display.](Docs/img/arrangement-vertical-above.svg) | ![External Below. External monitor below the built-in display.](Docs/img/arrangement-vertical-below.svg) |

### Toggle and Swap

**Toggle** switches between side by side and stacked. It uses your preferred preset for the destination orientation, or the last-used one if you’ve enabled that setting. **Swap** reverses the displays within the current orientation. The map calls External Below “Built-in Above”.

![Arrangement map. Swap exchanges Left with Right and Above with Below. Toggle switches between the horizontal and vertical groups.](Docs/img/arrangements-map.svg)

<details>
<summary>Text-only diagrams</summary>

```text
External Left       External Right
[Ext][Mac]          [Mac][Ext]

External Above      External Below
[Ext]               [Mac]
[Mac]               [Ext]

Swap   Left <-> Right or Above <-> Below
Toggle Side by side <-> Stacked, using your settings
```

</details>

## Multiple external monitors in v1.0

Connect more than one external monitor and the main window selects **Multiple Externals**. Drag displays in the scaled preview or use the placement controls to build rows, stacks, or chains of screens. The primary display stays anchored as you work. You can also rotate a compatible external monitor between landscape and portrait.

Changes stay in a draft until you click **Apply Layout**. Each display must be connected to the rest of the layout through shared edges, with no overlap. **Revert Preview** discards draft edits and **Undo** restores the full layout from before the last applied change. The four presets are for a MacBook with one external monitor. [Multi-display design](Docs/reliability-and-multiple-displays.md)

## Default keyboard shortcuts

These global shortcuts use Control (`⌃`) and Option (`⌥`). Change, disable, or reset them in **Settings → Keyboard Shortcuts**.

| Action | Shortcut | Result |
| --- | --- | --- |
| Toggle arrangement | `⌃⌥D` | Switch between side by side and stacked |
| Swap displays | `⌃⌥S` | Reverse the displays within the current orientation |
| Apply horizontal | `⌃⌥H` | Use your configured side-by-side preset |
| Apply vertical | `⌃⌥V` | Use your configured stacked preset |
| Undo | `⌃⌥Z` | Restore the layout from before your last change |

## Quick start

To build from source, use a Mac running macOS 13 Ventura or later with full Xcode 16 or newer and XcodeGen on your `PATH`. For a Homebrew-free setup, follow XcodeGen’s **Make** installation instructions. [XcodeGen installation](https://github.com/yonaskolb/XcodeGen#installing)

Run these commands from the DisplayShift source directory.

```sh
xcodegen generate
Scripts/build.sh
open build/Build/Products/Release/DisplayShift.app
```

With one external monitor connected in extended mode, click the preset that matches your desk. With multiple external monitors, use **Multiple Externals** in the main window.

To make a disk image for your own Mac, run `Scripts/package.sh --dmg`. It creates `build/DisplayShift-<version>.dmg` containing an ad-hoc-signed app. For public distribution outside the Mac App Store, build a release with a **Developer ID Application** signature and the hardened runtime, then notarize and staple it. When you offer the binary for download, give recipients equivalent access to that build’s Corresponding Source at no extra charge under GPLv3 §6. [Build and signing guide](DEVELOPMENT.md#code-signing-and-notarization) · [Apple notarization guide](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution/) · [GPLv3](https://www.gnu.org/licenses/gpl-3.0.en.html)

## How it works

DisplayShift uses SwiftUI and AppKit for its interface, with a pure Swift engine for geometry and layout validation. The configuration service applies display origins through a guarded CoreGraphics transaction, checks the result against the live layout, and can attempt one rollback if verification fails. CoreGraphics callbacks and macOS notifications refresh the preview when the display setup changes or the Mac wakes. [Architecture](ARCHITECTURE.md)

## Testing

The project documents 148+ automated XCTest cases covering geometry, arrangement detection, shortcut handling, preferences, Undo, and configuration failures through test doubles. The manual hardware acceptance checklist covers behaviour that needs connected displays, including pointer travel, hot-plugging, sleep and wake, and primary-display preservation. [Testing record and checklist](TESTING.md)

## Project layout

```text
DisplayShift/
├── App/          App lifecycle, state, and window coordinators
├── Engine/       Preset geometry, detection, and validation
├── Models/       Display types, preferences, and layout drafts
├── Services/     Display configuration, monitoring, hotkeys, and login items
├── Views/        SwiftUI windows, menu-bar popover, and settings
├── Resources/    App metadata and assets
├── Tests/        XCTest suites and test doubles
├── Scripts/      Build and packaging tools
├── Docs/         Design notes and arrangement diagrams
└── project.yml   XcodeGen project definition
```

## Limitations

- Arrangement editing requires at least two active, extended displays. Turn off mirroring before arranging them.
- External rotation depends on the monitor and its macOS connection. The built-in display has no rotation control in DisplayShift.
- macOS may reposition open windows after a display layout changes.

## Roadmap

Beyond v1.0, areas to explore include broader testing across monitor sizes, docks, and connection types, and refining multi-display placement and keyboard accessibility based on real setups. [Changelog](CHANGELOG.md)

## Privacy

DisplayShift runs entirely offline, with no analytics, telemetry, update checker, or crash reporting. Preferences are stored locally. The diagnostics report is generated on your Mac and you decide whether to copy or share it. [Privacy policy](PRIVACY.md)

## License and links

Copyright (C) 2026 Christos Bouronikos. DisplayShift is free software under the GNU General Public License, version 3 or any later version. [License](LICENSE)

[GitHub repository](https://github.com/ChristosBouronikos/DisplayShift) · [Christos Bouronikos](https://cbouronikos.com) · [Development guide](DEVELOPMENT.md)
