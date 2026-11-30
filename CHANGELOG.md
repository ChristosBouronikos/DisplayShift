# Changelog

All notable changes to DisplayShift are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

Nothing yet.

## [1.0.0] - 2026-11-30

First tagged release. Source available under GPL-3.0; ad-hoc signed DMG for
local use (Developer ID signing and notarization are not yet configured).

### Added

- Main window with Dock icon alongside the menu-bar item and popover, and a
  native status window explaining unsupported connection states.
- Multiple external monitor support: a dedicated layout editor tab with drag
  snapping, placement controls, 90-degree rotation for externals, validation,
  Apply/Revert/Undo, and the primary display anchored.
- About tab with author, site and support links; Settings window managed by a
  single native opener; 183 automated tests including the shared editor.

### Changed

- Preferences and build metadata now report version 1.0.0.
- Documentation and README rewritten for the public release.

### Notes

- Physical hardware acceptance checks (real multi-monitor apply, rotation,
  hot-plug, sleep/wake, VoiceOver) remain outstanding; see TESTING.md.

## [0.1.0] - 2026-11-30

Initial prototype. First public, source-only release.

### Added

- Menu-bar app (`LSUIElement`, no Dock icon) for macOS 13 Ventura and later,
  built with SwiftUI, AppKit, and CoreGraphics.
- Four arrangement presets for a MacBook's built-in display plus one external
  monitor:
  - external left / built-in right (horizontal)
  - built-in left / external right (horizontal)
  - external above / built-in below (vertical)
  - built-in above / external below (vertical)
- Automatic centring, plus top/bottom alignment for horizontal arrangements and
  left/right alignment for vertical arrangements.
- Toggle command: switch between the horizontal and vertical presets.
- Swap command: reverse the two displays' positions while keeping the
  orientation and the primary display.
- Direct preset selection from the menu-bar popover.
- Undo: restore the last pre-change arrangement, including custom arrangements
  that were not created by the app.
- Pure geometry engine (`DisplayLayoutEngine`, `ArrangementDetector`,
  `GeometryValidator`) that normalizes the primary display to `(0, 0)`, rounds
  to whole points, and validates adjacency, overlap, gaps, and `Int32` range.
- Display changes applied inside a single CoreGraphics transaction with
  per-call return-code checks, bounded verification, and a single rollback
  attempt on failure.
- Arrangement detection from live display rectangles; custom arrangements are
  preserved rather than overwritten.
- Live arrangement preview in the menu-bar popover, using the displays' true
  relative aspect ratios (negative coordinates supported).
- 2×2 preset grid with active and preferred highlighting.
- Status reporting for unsupported setups: mirrored displays, more than two
  displays, a single display, and clamshell mode.
- Global keyboard shortcuts via Carbon `RegisterEventHotKey`:
  - Toggle — ⌃⌥D
  - Swap — ⌃⌥S
  - Horizontal — ⌃⌥H
  - Vertical — ⌃⌥V
  - Undo — ⌃⌥Z
- Shortcuts can be re-recorded, individually disabled, reset, and are checked
  for duplicates.
- Settings window with General, Arrangements, Keyboard Shortcuts, Displays, and
  About tabs.
- Launch at login through `SMAppService`.
- Optional confirmation prompt before applying an arrangement.
- Optional direct-click mode (a plain menu-bar click applies the toggle target).
- Optional "remember last used" presets for Toggle.
- Optional session-only display configuration (changes are not made permanent).
- Per-display information (ID, name, size, scaling, refresh rate) with refresh
  and copy-diagnostics actions.
- Preferences persisted locally in `UserDefaults`; restore-defaults action.
- Event-driven display monitoring (`CGDisplayRegisterReConfigurationCallback`
  and AppKit/workspace notifications) with debouncing; no polling.
- No third-party dependencies, no network access, no analytics.

### Known limitations

- Exactly two displays: one built-in and one external. Multiple external
  monitors, single-display setups, and mirroring are reported as unsupported.
- The app changes display origins only. It never changes resolution, scaling,
  refresh rate, HDR, rotation, colour profile, brightness, mirroring, or the
  primary display designation.
- macOS may reposition open windows after a display change. DisplayShift never
  moves windows itself.
