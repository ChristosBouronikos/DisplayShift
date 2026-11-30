# DisplayShift

**Instantly arrange your MacBook + external monitor from the menu bar.**

![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-blue)
![Swift](https://img.shields.io/badge/Swift-5-orange)
![UI](https://img.shields.io/badge/UI-SwiftUI%20%2B%20AppKit-blueviolet)
![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue.svg)
![Privacy](https://img.shields.io/badge/offline%20%C2%B7%20no%20telemetry-success)

**Version 0.1.0 (prototype)** · native Swift, zero third-party dependencies ·
GPL-3.0 licensed

## What it does

DisplayShift is a menu-bar utility (`LSUIElement`, no Dock icon) that answers
the common two-display question — "which side is my monitor on today?" —
without a trip through System Settings' drag-and-drop arrangement diagram.
Only display *origins* are ever changed: resolution, scaling, refresh rate,
HDR, rotation, colour profile, brightness, mirroring and the primary
designation are left untouched. Every change runs through one guarded
CoreGraphics transaction with bounded verification and a single rollback on
failure. Undo restores the arrangement in effect before the last change —
including custom arrangements made in System Settings. The app is fully
offline and event-driven (no polling).

- Menu-bar utility with four one-click arrangements for a MacBook plus one
  external monitor.
- **Toggle** flips between horizontal and vertical; **Swap** reverses the two
  displays within the current orientation, keeping the primary display.
- Global hotkeys and **Undo** for the previous arrangement.
- Live preview and a 2×2 preset grid in the popover; Settings for preferred
  presets, alignment, hotkeys, launch at login, and reset to defaults.
- Works with any MacBook and any single external monitor; nothing about make,
  model, or resolution is hardcoded.
- Fully offline — no network requests, no telemetry.

## The four arrangements

| | External display on the left | External display on the right |
| --- | --- | --- |
| **Side by side (horizontal)** | **External Left**<br/>![Diagram: an external display 2560 by 1440 on the left, the MacBook built-in display 1470 by 956 on the right, vertically centred, hotkey control-option-H](Docs/img/arrangement-horizontal-left.svg) | **External Right**<br/>![Diagram: the MacBook built-in display 1470 by 956 on the left, an external display 2560 by 1440 on the right, vertically centred, hotkey control-option-H](Docs/img/arrangement-horizontal-right.svg) |
| **Stacked (vertical)** | **External Above**<br/>![Diagram: an external display 2560 by 1440 above the MacBook built-in display 1470 by 956, horizontally centred, hotkey control-option-V](Docs/img/arrangement-vertical-above.svg) | **External Below**<br/>![Diagram: the MacBook built-in display 1470 by 956 above an external display 2560 by 1440, horizontally centred, hotkey control-option-V](Docs/img/arrangement-vertical-below.svg) |

### How the four arrangements relate

<img src="Docs/img/arrangements-map.svg" alt="Map of the four display arrangements showing Swap and Toggle transitions" width="720">

<details>
<summary>Text-only view</summary>

```text
External left (⌃⌥H)              External right (⌃⌥H)
┌──────────┐┌──────┐             ┌──────┐┌──────────┐
│   Ext    ││ Mac  │             │ Mac  ││   Ext    │
└──────────┘└──────┘             └──────┘└──────────┘

External above (⌃⌥V)             Built-in above (⌃⌥V)
┌──────────┐                     ┌──────┐
│   Ext    │                     │ Mac  │
└──────────┘                     └──────┘
   ┌──────┐                        ┌──────────┐
   │ Mac  │                        │   Ext    │
   └──────┘                        └──────────┘
```
</details>

## Default keyboard shortcuts

Global shortcuts that work while other apps are frontmost. Re-record,
disable, or reset them in **Settings → Keyboard Shortcuts**.

| Action | Default shortcut | Notes |
| --- | --- | --- |
| Toggle horizontal ↔ vertical | ⌃⌥D | Preferred or last-used preset for the target orientation |
| Swap display positions | ⌃⌥S | Keeps orientation and primary display |
| Apply horizontal preset | ⌃⌥H | Applies your preferred horizontal preset |
| Apply vertical preset | ⌃⌥V | Applies your preferred vertical preset |
| Undo last change | ⌃⌥Z | Restores the pre-change snapshot |

## Install & build

Prerequisites: macOS 13+, Xcode 16+, and
[XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
The `.xcodeproj` is generated from `project.yml`; generate it, build, and run:

```sh
xcodegen generate
Scripts/build.sh
open build/Build/Products/Release/DisplayShift.app
```

For code signing and notarization, see DEVELOPMENT.md.

## Testing

Ships with an automated XCTest suite (`xcodebuild -project DisplayShift.xcodeproj -scheme DisplayShift test`); details in [TESTING.md](TESTING.md).

## Limitations

- Exactly two displays: one built-in plus one external. Single-display,
  two-external and clamshell setups are reported as unsupported.
- No mirroring support — turn mirroring off first.
- macOS may reposition windows when display geometry changes; DisplayShift
  never moves windows itself and cannot prevent this.

## License

DisplayShift is free software licensed under the GNU General Public License
v3.0. Copyright (C) 2026 Christos Bouronikos. See [LICENSE](LICENSE) for the
full text, or read it online at
[https://www.gnu.org/licenses/gpl-3.0.html](https://www.gnu.org/licenses/gpl-3.0.html).

Sharing a compiled build? GPL-3.0 requires you to provide the source as well —
see [DEVELOPMENT.md](DEVELOPMENT.md#code-signing-and-notarization) first.
