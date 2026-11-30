# DisplayShift

**Rearrange your Mac's displays in one click, from the menu bar, a keystroke, or a drag-and-drop editor.**

![macOS 13+](https://img.shields.io/badge/platform-macOS%2013%2B-blue)
![Swift 5](https://img.shields.io/badge/language-Swift%205-orange)
![SwiftUI + AppKit](https://img.shields.io/badge/UI-SwiftUI%20%2B%20AppKit-blueviolet)
[![GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue.svg)](LICENSE)
![Offline, no telemetry](https://img.shields.io/badge/offline%20%C2%B7%20no%20telemetry-success)

Move your MacBook from one side of the external monitor to the other and your pointer should cross screens in the same direction. In System Settings that is a drag-and-drop chore; with DisplayShift it is a click or **⌃⌥D**. For bigger desks, a layout editor arranges several external monitors, rotation included. It is a small native app with no dependencies, no network access and no permission prompts. [Build it](#quick-start) or grab the DMG from the [Releases page](https://github.com/ChristosBouronikos/DisplayShift/releases).

## Features

- **Four one-click arrangements.** Put one external monitor left, right, above or below the built-in display. Displays are centered on each other automatically; Settings offers edge alignment (top/bottom or left/right) instead.
- **Toggle, Swap, or go direct.** Toggle flips side by side ↔ stacked, Swap reverses the current one, and a 2×2 grid in the menu-bar popover applies any preset. All of it is available as global shortcuts.
- **Verified live preview.** The preview is drawn from the displays' real frames as macOS reports them, not from what the app last asked for. Layouts you made in System Settings are shown, and left alone, as "custom".
- **One-step Undo.** Restores the exact layout from before your last change, rotations included, even if that layout was never made by DisplayShift. It refuses to run if the displays have changed since.
- **Multiple external monitors (new in 1.0).** The **Multiple Externals** tab edits every active display at once: drag with edge snapping, use Left/Right/Above/Below placement buttons, rotate externals in 90° steps, then Apply, Revert or Undo. The primary display stays anchored.
- **Menu bar and Dock.** A status item with a popover for quick changes, plus a main window (with a Dock icon) for the editor and status. Settings (General, Arrangements, Keyboard Shortcuts, Displays, About) covers preferred presets, alignment, shortcuts and launch at login via the system `SMAppService`.
- **Event-driven.** CoreGraphics reconfiguration callbacks and wake notifications refresh the state, so there is no polling loop and the app sits idle.

## Four arrangements

Side-by-side presets line up the vertical centers; stacked presets line up the horizontal centers. None of them ever changes which display is primary. The monitor sizes in the diagrams are illustrative.

| | Left or above | Right or below |
| --- | --- | --- |
| **Side by side** (⌃⌥H) | ![External Left: a 2560 × 1440 external display to the left of the 1470 × 956 built-in display, vertically centered.](Docs/img/arrangement-horizontal-left.svg) | ![External Right: the 1470 × 956 built-in display to the left of a 2560 × 1440 external display, vertically centered.](Docs/img/arrangement-horizontal-right.svg) |
| **Stacked** (⌃⌥V) | ![External Above: a 2560 × 1440 external display above the 1470 × 956 built-in display, horizontally centered.](Docs/img/arrangement-vertical-above.svg) | ![External Below: the 1470 × 956 built-in display above a 2560 × 1440 external display, horizontally centered.](Docs/img/arrangement-vertical-below.svg) |

**Swap** exchanges the two displays within the current orientation (Left ↔ Right, Above ↔ Below). **Toggle** moves between orientations, using your preferred preset for the destination, or the last one you used if you turn on "Remember last used display positions". The map labels External Below as "Built-in Above".

<img src="Docs/img/arrangements-map.svg" alt="Map of the four arrangements: Swap (⌃⌥S) connects Left with Right and Above with Below; Toggle (⌃⌥D) connects the side-by-side pair with the stacked pair." width="720">

<details>
<summary>Text-only view</summary>

```text
External Left   External Right      External Above   External Below
[Ext][Mac]      [Mac][Ext]          [Ext]            [Mac]
                                    [Mac]            [Ext]

Swap    Left <-> Right, Above <-> Below
Toggle  side by side <-> stacked
```

</details>

## Multiple external monitors

With more than one external monitor connected, the main window opens on **Multiple Externals**. Drag displays in the scaled preview, or select one and use the placement buttons, to build rows, stacks or chains. **Rotate 90°** is offered for external monitors only; the built-in panel is never rotated, and the primary display can't be moved.

Everything is a draft until you press **Apply Layout**. A draft must have no overlaps and every display must share an edge with another, otherwise Apply stays disabled. **Revert Preview** discards the draft; **Undo** restores the previous live layout. The one-click presets and their shortcuts deliberately refuse setups with more than one external, rather than moving only some of the displays. Design notes: [reliability-and-multiple-displays.md](Docs/reliability-and-multiple-displays.md).

## Keyboard shortcuts

Global shortcuts work while any app is frontmost. Re-record, disable or reset them in **Settings → Keyboard Shortcuts**; duplicates are flagged.

| Action | Default | What it does |
| --- | --- | --- |
| Toggle | `⌃⌥D` | Switch between side by side and stacked |
| Swap | `⌃⌥S` | Reverse the displays within the current orientation |
| Horizontal | `⌃⌥H` | Apply your preferred side-by-side preset |
| Vertical | `⌃⌥V` | Apply your preferred stacked preset |
| Undo | `⌃⌥Z` | Restore the layout from before the last change |

## Quick start

Requires macOS 13 Ventura or later, **Xcode 16+** and [XcodeGen](https://github.com/yonaskolb/XcodeGen#installing) (`brew install xcodegen`). Run from the repository root:

```sh
xcodegen generate                  # DisplayShift.xcodeproj is generated from project.yml
Scripts/build.sh                   # Debug + Release builds into build/
open build/Build/Products/Release/DisplayShift.app
Scripts/package.sh --dmg           # optional: build/DisplayShift-<version>.dmg
```

Connect one external monitor in extended (not mirrored) mode and click a preset, or connect several and use **Multiple Externals**. The app is **ad-hoc signed**: that is fine on the Mac that built it, but other Macs will show an unidentified-developer warning, and the build cannot be notarized as is. Public distribution needs a Developer ID signature, hardened runtime and notarization (not yet done for 1.0.0); see [DEVELOPMENT.md](DEVELOPMENT.md#code-signing-and-notarization).

**GPL note:** if you pass on a binary, GPL-3.0 §6 requires you to offer the matching Corresponding Source too. [Details](DEVELOPMENT.md#distributing-gpl-30-builds).

## How it works

A pure Swift engine computes and validates geometry (primary normalized to (0, 0), whole points, no overlaps or gaps). A configuration service applies all display origins in one guarded CoreGraphics transaction, re-reads the live layout to verify it, and attempts a single rollback if verification fails. Rotation is the one exception: CoreGraphics has no public API for it, so it goes through a dynamically loaded, ABI-checked private **MonitorPanel** interface, isolated in one bridge. See [ARCHITECTURE.md](ARCHITECTURE.md).

## Testing

An automated XCTest suite ships with the project (183 tests at the last recorded run; run it with `xcodebuild -project DisplayShift.xcodeproj -scheme DisplayShift test`). It covers geometry, detection, preferences, shortcuts, monitoring, Undo, and the apply/rollback paths through injected test doubles, none of which touches real displays. Hardware behavior (applying rotation, several physical externals, hot-plug, sleep/wake, real rollback) is a separate manual checklist that has **not** been completed. [TESTING.md](TESTING.md) has the full record, including exactly what was and wasn't run.

## Project layout

```text
App/        Lifecycle, AppState, status item and main-window coordinators
Engine/     Preset geometry, arrangement detection, validation
Models/     Display types, preferences, multi-display draft layout
Services/   CoreGraphics configuration, monitoring, hotkeys, login item, rotation bridge
Views/      Main window, layout editor, menu-bar popover, Settings
Tests/      XCTest suites and test doubles
Scripts/    build.sh, package.sh, icon generator
Docs/       Design notes and arrangement diagrams
project.yml XcodeGen definition (the .xcodeproj is generated from it)
```

## Limitations

- Arranging needs at least two active, extended displays; turn mirroring off first. A lone external monitor (lid closed, nothing else) is reported as unsupported.
- Rotation uses a private macOS interface: it is not App Store-compatible, depends on the display and macOS version, and reports an error where it is unavailable.
- Undo and rollback reject a changed display setup instead of applying an out-of-date layout.
- macOS may move open windows when the layout changes. DisplayShift never moves windows itself.
- Multi-display apply and rotation have been exercised through tests and a native UI inspection, not on a physical multi-monitor desk. Closed-lid setups with two or more externals are accepted by the code but untested.

## Roadmap

Ideas, **not implemented and not promised**: hardware validation across more monitors, docks and macOS versions; Developer ID signed and notarized releases; refinements to multi-display placement and keyboard accessibility based on real-world feedback. See [CHANGELOG.md](CHANGELOG.md).

## Privacy

DisplayShift is fully offline: no network requests, analytics, telemetry, update checks or crash reporting, and it asks for no Accessibility, Screen Recording, Input Monitoring or administrator permissions. Preferences live in local `UserDefaults`. The Displays tab can build a diagnostics report in memory; it leaves your Mac only if you paste it somewhere. [PRIVACY.md](PRIVACY.md)

## License

Copyright (C) 2026 Christos Bouronikos. DisplayShift is free software under the [GNU General Public License v3.0](LICENSE) or, at your option, any later version. Made by [Christos Bouronikos](https://cbouronikos.com) · [Repository](https://github.com/ChristosBouronikos/DisplayShift)
