# DisplayShift

**Arrange your Mac displays, from one external monitor to a full desk setup.**

![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-blue)
![Swift](https://img.shields.io/badge/Swift-5-orange)
![UI](https://img.shields.io/badge/UI-SwiftUI%20%2B%20AppKit-blueviolet)
![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue.svg)
![Privacy](https://img.shields.io/badge/offline%20%C2%B7%20no%20telemetry-success)

**Version 0.1.0 (prototype)** · native Swift, zero third-party dependencies ·
GPL-3.0 licensed

## What it does

DisplayShift opens a native window and has both a Dock icon and a menu-bar
shortcut. The **Single External** and **Multiple Externals** tabs share the same
draggable layout editor with portrait/landscape rotation. Single External
also has a compact Quick Presets menu for staging four arrangements. It opens
automatically when more than one active external monitor is detected.

Preview edits stay local until **Apply Layout**. The main display stays fixed;
other displays snap at their edges, and overlapping or disconnected drafts
cannot be applied. Select a monitor to rotate it or position it with the
Left/Right/Above/Below buttons; double-clicking an external monitor also turns
it 90° in the preview. **Revert Preview** discards unapplied edits.
The **About** tab contains author contact details and the PayPal donation link.
Settings opens from the gear button or Command-comma.

The four presets change origins only. The editor also changes an external
monitor's rotation when requested; it never rotates the built-in panel or
changes the primary designation. Rotation uses a dynamically checked private
macOS MonitorPanel interface, so support depends on macOS and the display.
Unavailable or unverified rotation produces an error. Position changes use
one guarded CoreGraphics transaction, with bounded verification and one
best-effort rollback after a partially applied edit. Undo restores every
display's saved position and rotation. The app is fully offline and
event-driven; polling is limited to verifying an operation in progress.

- Native window and menu-bar controls with four one-click arrangements for a MacBook plus one
  external monitor.
- **Toggle** flips between horizontal and vertical; **Swap** reverses the two
  displays within the current orientation, keeping the primary display.
- Global hotkeys and **Undo** for the previous arrangement.
- Live preview and a 2×2 preset grid in the popover; Settings for preferred
  presets, alignment, hotkeys, launch at login, and reset to defaults.
- Multiple-monitor layouts support different sizes, rotated screens, and two
  or more external displays with the lid closed. No make, model or resolution
  is hardcoded.
- Fully offline — no network requests, no telemetry.

## The four arrangements

| | External display on the left | External display on the right |
| --- | --- | --- |
| **Side by side (horizontal)** | **External Left**<br/>![Diagram: an external display 2560 by 1440 on the left, the MacBook built-in display 1470 by 956 on the right, vertically centered, hotkey control-option-H](Docs/img/arrangement-horizontal-left.svg) | **External Right**<br/>![Diagram: the MacBook built-in display 1470 by 956 on the left, an external display 2560 by 1440 on the right, vertically centered, hotkey control-option-H](Docs/img/arrangement-horizontal-right.svg) |
| **Stacked (vertical)** | **External Above**<br/>![Diagram: an external display 2560 by 1440 above the MacBook built-in display 1470 by 956, horizontally centered, hotkey control-option-V](Docs/img/arrangement-vertical-above.svg) | **External Below**<br/>![Diagram: the MacBook built-in display 1470 by 956 above an external display 2560 by 1440, horizontally centered, hotkey control-option-V](Docs/img/arrangement-vertical-below.svg) |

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
The preset, Toggle and Swap shortcuts require one built-in and one external
display. With additional externals, use the editor; Undo works for either tab.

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

- The single-external presets require one active built-in and one external
  monitor. The editor requires at least two active, separate displays.
- Display rotation uses a private macOS interface and is not suitable for an
  App Store build. Some displays or future macOS versions may not support it.
- Undo and rollback reject changed monitor identities, primary displays or
  incompatible sizes rather than applying an obsolete layout.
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
