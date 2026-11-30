# DisplayShift — Testing Record

Last updated: 2026-11-30 (shared display editor, Settings and author tab — 183 automated tests plus native preview checks)

## Environment

| Item | Value |
|---|---|
| Xcode | 27.2 (Build 27B52) |
| Swift compiler | Swift 6.4 toolchain (project pinned to Swift 5 language mode, `SWIFT_VERSION=5.0`) |
| macOS | 27.2.1 (26B131), arm64 |
| Deployment target | macOS 13.0 |
| Project generator | xcodegen 2.48.0 |
| Signing | Ad-hoc (`CODE_SIGN_IDENTITY="-"`, `CODE_SIGN_STYLE=Manual`) |

## Shared editor, Settings and About follow-up

A fresh Debug test run passed **183 tests with zero failures**:
`xcodebuild -project DisplayShift.xcodeproj -scheme DisplayShift -configuration Debug -derivedDataPath /tmp/displayshift-assessment-20261130 test`.
Log: `/tmp/displayshift-ui-final-tests.log`. The corresponding Release build
uses `-configuration Release build`; log: `/tmp/displayshift-ui-release.log`.

Both arrangement tabs now instantiate `DisplayLayoutEditorView`. The single
external tab stages presets using the draft's current orientation and logical
sizes, with tests for both primary choices, all four presets, and refusing to
move a subset of a larger setup. Editor preset Apply retains the existing
remember-last-used preference behavior. The baseline remains untouched.

The Settings regression failed against the original selector-based opener
(the runtime explicitly requested SettingsLink). The replacement owns one
native Settings window. Its test verifies opening, reuse without duplicates,
closing and reopening. Gear buttons and Command-comma use the same opener.

All four SVG diagrams were rendered with Quick Look and checked visually.
“Centered” is consistent in the diagrams and accessibility descriptions; the
horizontal cue labels were moved clear of the monitor rectangles. No
“centred” remains in current diagrams, views, model descriptions or README.

The About tab follows Multiple Externals and contains Bouronikos Christos,
`https://cbouronikos.com`, `mailto:chrisbouronikos@gmail.com`, and
`https://paypal.me/christosbouronikos`. Native checks below cover the actual
visible controls without opening external links or changing physical displays.

## Earlier automated results (historical)

All three commands were run against `DisplayShift.xcodeproj` (re-generated with
`xcodegen generate`) and succeeded:

1. `xcodebuild -project DisplayShift.xcodeproj -scheme DisplayShift -configuration Debug build`
   → `** BUILD SUCCEEDED **`
2. `xcodebuild -project DisplayShift.xcodeproj -scheme DisplayShift test`
   → `** TEST SUCCEEDED **` — **148 tests, 0 failures**:

   | Suite | Tests | Failures |
   |---|---|---|
   | ArrangementDetectorTests | 18 | 0 |
   | DisplayConfigurationServiceTests | 21 | 0 |
   | DisplayLayoutEngineTests | 19 | 0 |
   | EngineEdgeCaseTests | 19 | 0 |
   | GeometryValidatorTests | 18 | 0 |
   | GlobalHotkeyServiceTests | 13 | 0 |
   | PreferencesTests | 27 | 0 |
   | UndoAndRememberTests | 13 | 0 |
   | **Total** | **148** | **0** |

   Sample tail of the final run:
   ```
        Executed 148 tests, with 0 failures (0 unexpected) in 2.413 (2.469) seconds
   ** TEST SUCCEEDED **
   ```
3. `xcodebuild -project DisplayShift.xcodeproj -scheme DisplayShift -configuration Release build`
   → `** BUILD SUCCEEDED **`

No signing overrides were needed on the command line; the ad-hoc identity from
`project.yml` was sufficient.

## Reliability and multiple-display editor pass

The previous 148-test record below is historical. A fresh run of
`xcodebuild -project DisplayShift.xcodeproj -scheme DisplayShift -configuration Debug -derivedDataPath /tmp/displayshift-assessment-20261130 test`
passed **179 tests with 0 failures** after the review fixes. Release built successfully with the same
project, scheme and derived-data path and `-configuration Release build`.
Logs for this working session are `/tmp/displayshift-reviewed-tests.log`
and `/tmp/displayshift-final-release.log`.

New coverage exercises the actual configuration service with injected effects:
transaction-owned Undo snapshots, changed primary rejection, changed display
identity/size/activity/mirroring, topology changes, one safe rollback, three
monitors including portrait rotation and full restore, stale drafts,
unavailable rotation, partial rotation failure and replacement during rotation
preflight. The pure multi-display model covers default tab selection, mixed
sizes, negative origins, snapping, rotation cycles, connected placement,
overlap, disconnected screens, invalid geometry and external-only setups.
Monitoring tests block an in-flight discovery read and prove newer events and
sleep suppress the obsolete result; both tests failed before the fix.

The final review added regressions for outside movement during capability
checks, unrelated rotation during origin-only apply, unresolved asynchronous
rotation requests, and notifications during sleep. Rollback only compensates
rotations actually submitted by the operation. A timed-out request is
compensated even if its old angle remains visible, and recovery is reported
as unconfirmed because MonitorPanel has no cancellation/completion contract.
The editor retains a failed draft when its live baseline is unchanged.
Duplicate display names receive consistent numbered labels, with selected
state and staged origins exposed to accessibility. Five Objective-C tests
exercise complete method ABI checks without touching physical displays.

Native UI checked through the actual Debug app with a built-in panel and one
external Odyssey G5: Single External is the initial tab; Multiple Externals
shows selectable monitors and the live layout; Rotate 90° updates the draft
size/angle; overlap and disconnected layouts disable Apply; Right placement
produces a valid portrait draft and enables Apply; dragging changes the draft;
Revert restores the live layout; the built-in panel cannot rotate and the main
display is anchored. No Apply button was pressed during UI inspection and no
physical display setting was changed. A preview accessibility-label issue
found in that pass was corrected by making the preview a containing element.

**Not run on physical hardware:** applying portrait/landscape rotation,
rotation availability on different macOS/display combinations, a layout with
two physical externals, reconnect or sleep/wake during a real transaction,
real rollback, session-only rotation persistence, and VoiceOver speech.
Unit tests verify injected configuration/rotation calls, not those hardware
gates. Rotation is an explicitly requested private MonitorPanel operation;
origin changes remain public CoreGraphics transactions. A session-only
preference controls origin persistence; MonitorPanel does not expose an
associated session/permanent option for rotation.

The final copied Release app was also inspected natively: monitor buttons
now expose unique labels, staged origins and selected state; only the external
monitor offers the rotate accessibility action. A portrait draft remained
intact after switching tabs and was reverted afterward. No physical Apply
was performed. The app was left showing the live layout in the editor.

A read-only native probe of the final bridge reported the built-in panel as
not rotatable and the connected external monitor as rotatable; both remained
at 0 degrees. The probe checked capability only and did not call the setter.
The verified ad-hoc Release app is copied to
`build/reliability-multiple-displays/DisplayShift.app`.

The separate unsupported-state window was removed. Connection status and
Check Again now live in the main window; passive refreshes never reopen it.
The two historical window sections below describe earlier builds.

## Visible unsupported-state window (verified on screen)

Launching the Release build with only the built-in display connected (external
unplugged) and a fullscreen app active: a native window appears over the
fullscreen content titled "No external display connected", explaining that only
the built-in display is active and that arrangements are disabled until the
external monitor is connected, with "Check Again" and "Quit DisplayShift"
buttons and a hint about the menu-bar icon. Verified by capturing the actual
screen after launch (screenshot: `Docs/reviews/status-window-visual-check.png`
in the working session). All 148 tests still pass after this change.

## Main window and Dock icon (verified on screen)

Per the author's request the app is no longer menu-bar-only: `LSUIElement` is
false, activation policy is `.regular`, and a native main window opens on every
launch (and again when the Dock icon is clicked with no visible windows). The
menu-bar status item and popover remain available. Verified by capturing the
screen after relaunching the packaged Release build: DisplayShift was
frontmost in the Dock/menu, and the window showed "Ready / 2 displays", the
live arrangement preview, the four primary controls, the 2×2 preset grid with
the active preset highlighted, and the secondary controls. All 148 tests pass
after this change.

## Adversarial bug hunts and fixes (final pass)

Five independent read-only reviewers (free OpenCode Go models) traced the
code paths after the earlier audits. Confirmed and fixed:

- **Undo rejected its own snapshot** — the staleness check compared the
  pre-change origins with the post-change live layout. Removed the origin
  comparison (validation is about connected displays); regression test now
  simulates the real post-apply layout.
- **Invalid CoreGraphics ref after complete** — `CGCompleteDisplayConfiguration`
  consumes the ref even on error; both error paths now clear it without
  calling `CGCancelDisplayConfiguration`. The two tests that expected a cancel
  were corrected to the SDK ownership contract.
- **Callback-context use-after-free** — both callback services now release the
  retained `userInfo` box only after successful removal, and monitoring can
  retry a previously failed removal.
- **Snapshot identity consistency** — validation, AppState's undo gate and
  restore now agree: changed runtime IDs and reused IDs with a different
  stable identity or geometry are rejected.
- **Swap from tiny-overlap custom layout** — side detection now uses frame
  midpoints on the inferred orientation axis instead of strict edge tests.
- **Invalid persisted presets** — decoded presets are normalized by
  orientation, so a corrupt payload can't make Apply Horizontal go vertical.
- **Distribution integrity** — bundle metadata now credits Christos
  Bouronikos under GPL-3.0, the LICENSE is bundled inside the .app, and
  README/DEVELOPMENT explain GPL §6 source obligations for sharing binaries.

Full evidence: `Docs/reviews/bughunt-*.md`. All fixes were re-verified with the
148-test suite and a fresh Debug + Release build.

## Smoke test (automated, performed on real hardware)

Run against the built binaries on the development machine (DELL S2722QC 3840×2160
external as primary + built-in Retina LCD) — full report in
`Docs/reviews/smoke-test.md`:

| Criterion | Result |
|---|---|
| Launch | PASS — process up, coordinator started ~0.5 s after `open` |
| Alive through 165 s idle | PASS — same PID at 38 s / 105 s / 165 s, no restart |
| Idle CPU | PASS — **0.0 %** at all three samples |
| Idle memory | PASS — ~24–25 MB steady state (one 67 MB startup transient from mapped frameworks; target is < 50 MB sustained) |
| App errors in OSLog | PASS — none from `app.displayshift` |
| Display arrangement untouched at launch | PASS — before/after `system_profiler` profiles identical |
| Clean quit (SIGTERM) | PASS — process exits, coordinator teardown logged |

A shorter re-smoke after the final rebuild (Release configuration) confirmed the
same: launch, 20 s alive at 0.0 % CPU, clean SIGTERM quit.

## Fixes required to get here

Compile fixes (code):

- `App/AppDelegate.swift` — new file (integration pass); explicitly marked
  `@MainActor` because the delegate must construct and drive the
  `@MainActor` coordinator.
- `App/AppCoordinator.swift` — new file (composition root): builds the
  concrete service graph, wires monitoring → `AppState.refreshDisplays`,
  hotkey actions → AppState commands, re-registers hotkeys on shortcut
  changes, installs the status item.
- `App/StatusItemCoordinator.swift` — new file: `NSStatusItem` + transient
  `NSPopover` with `MenuBarView`, direct-click toggle mode support.
- `App/DisplayShiftApp.swift` — replaced the Wave-1 stub with the real
  `@main` entry (exactly one `@main` in the project), `Settings` scene only —
  no `MenuBarExtra`.
- `App/AppState.swift` — `defaultConnectionState(_:)` marked `nonisolated`
  (it is pure logic and is used as a nonisolated resolver closure);
  `onShortcutsChanged` typed as `@MainActor () -> Void` so coordinators can
  call main-actor code from it safely.
- `Services/DisplayDiscoveryService.swift` — the CGDisplayMode C functions
  (`CGDisplayModeGetPixelWidth/PixelHeight/RefreshRate`) are removed in the
  current SDK; switched to the `CGDisplayMode` properties
  (`pixelWidth`, `pixelHeight`, `refreshRate`).
- `Services/DisplayConfigurationService.swift` — in `restore(snapshot:)` the
  parameter `snapshot` shadowed the private `snapshot(from:)` helper; the
  call is now `self.snapshot(from:)` (behaviour unchanged).
- `project.yml` — `Services/` and `Views/` were missing from the app target's
  source list; added, then re-ran `xcodegen generate`.

Test fixes: **none** — no test file was modified; no test contradicted the
pinned spec.

### Subsequent fix passes (audited)

After the integration pass, independent audits (`Docs/reviews/`) drove further
fixes, each verified by standalone `swiftc -typecheck` and the final 145-test
in-project run:

- **Engine/services**: snapshot validation now also matches by persistent
  identifier + size when runtime IDs were recycled; swap-from-custom can
  reverse the external display's *actual* side (`ArrangementPolicy.ExternalSide`,
  wired in `AppState.swapDisplays()`); `CGCancelDisplayConfiguration` return
  codes checked and logged; rollback-completion failure now cancels the
  rollback transaction; dead `onSnapshotCaptured` path removed; CG/Carbon
  callback `userData` lifetimes made symmetrical via retained boxes; the
  Carbon event handler is removed when zero shortcuts remain.
- **UI/AppState**: popover animation gated on Reduce Motion
  (`NSWorkspace.accessibilityDisplayShouldReduceMotion`, re-checked per
  open); Undo shows its configurable shortcut; compact diagrams never rely on
  colour alone ("Ext"/"Mac" markers at small sizes); the `.error` state has
  its own honest message; shortcut-recording cancel state matches its
  VoiceOver label; command buttons speak their shortcuts; popover width
  clamped to 300–360 pt; snapshot origin staleness check (1 pt tolerance);
  active-display count corrected.
- **Coverage**: `EngineEdgeCaseTests` (odd-dimension rounding direction
  pinned to half-away-from-zero, HiDPI classifier contract, portrait external
  geometry) and `UndoAndRememberTests` (preferred-vs-remembered policy,
  last-used recording through the real AppState with protocol fakes, undo
  restores the pre-change snapshot exactly once, stale-refusal on disconnect
  and on origin drift).
- **Startup observability**: the coordinator now logs the display inventory,
  detected arrangement, connection state and hotkey-registration outcome.

One documented interpretation: Toggle from a custom arrangement whose
orientation cannot be inferred assumes the current orientation is horizontal
and therefore targets the vertical preset. The spec's literal wording
("otherwise apply the preferred horizontal configuration") can be read
differently; the behaviour is pinned by
`PreferencesTests.testToggleFromCustomWithoutOrientationDefaultsToHorizontal`
and changing it is a one-line decision for the author.

## Manual hardware acceptance checklist

Every item below requires a physical MacBook with an external monitor and is
**NOT YET PERFORMED — requires physical MacBook + external monitor**.
Nothing in this section has been executed; there are no invented results.

- [ ] **NOT YET PERFORMED** — Horizontal, external left: displays move, external at (0,0), built-in vertically centered (top 0, bottom He−Hm).
- [ ] **NOT YET PERFORMED** — Horizontal, external right: built-in at (0,0), external at (Wm, (Hm−He)/2), vertically centered.
- [ ] **NOT YET PERFORMED** — Vertical, external above: external at (0,0), built-in horizontally centered ((We−Wm)/2, He).
- [ ] **NOT YET PERFORMED** — Vertical, external below: built-in at (0,0), external at ((Wm−We)/2, Hm), horizontally centered.
- [ ] **NOT YET PERFORMED** — Centering tolerance: alignment within 1 pt on all four arrangements, including mismatched aspect ratios/rotated external.
- [ ] **NOT YET PERFORMED** — Cursor movement is contiguous across the shared edge in all four arrangements (no dead bands).
- [ ] **NOT YET PERFORMED** — Primary display designation never changes after any preset, swap or undo (menu bar stays on the built-in panel if it was primary).
- [ ] **NOT YET PERFORMED** — Resolution, scaling (HiDPI/More Space), refresh rate and rotation unchanged after every operation.
- [ ] **NOT YET PERFORMED** — Global hotkeys fire while another app is frontmost (toggle ⇧⌃… defaults ^⌥D, ^⌥S, ^⌥H, ^⌥V, ^⌥Z), including from fullscreen apps.
- [ ] **NOT YET PERFORMED** — Rapid repeated hotkey presses do not overlap transactions (only one change lands; no half-applied layout).
- [ ] **NOT YET PERFORMED** — Custom arrangement made in System Settings survives an app relaunch untouched, and is detected as "custom" (swap disabled when orientation cannot be inferred).
- [ ] **NOT YET PERFORMED** — External display disconnected → connection state shows builtInOnly, controls disabled, Settings and Quit still usable.
- [ ] **NOT YET PERFORMED** — External display reconnected → state returns to ready and detection reflects the new layout without app restart.
- [ ] **NOT YET PERFORMED** — Sleep / wake cycle refreshes detection (external list and origins re-read).
- [ ] **NOT YET PERFORMED** — Clamshell (lid closed, external only) and lid reopen transitions behave sanely (no crash, no stray configuration).
- [ ] **NOT YET PERFORMED** — Mirrored pair → state shows mirrored, arrangement actions disabled with a clear message.
- [ ] **NOT YET PERFORMED** — More than two displays → unsupportedMultipleDisplays state, controls disabled.
- [ ] **NOT YET PERFORMED** — Fullscreen app on one display: arrangement change still applies; fullscreen app migrates sanely.
- [ ] **NOT YET PERFORMED** — Undo restores the exact previous layout, including restoring a custom arrangement captured before the first change; undo after a display change (size change/disconnect) reports a staleness error instead of moving windows onto a vanished monitor.
- [ ] **NOT YET PERFORMED** — "Launch at Login" toggle works from both the popover and Settings (SMAppService registers/unregisters; reflected in System Settings → Login Items).
- [ ] **NOT YET PERFORMED** — Settings persist across relaunch (preferred presets, alignments, remember-last-used, permanent vs session-only, direct-click mode, shortcuts).
- [ ] **NOT YET PERFORMED** — Menu bar popover opens on left-click (default mode) and the plain left-click applies the toggle in direct-click mode (right-click/Control-click opens the popover).
- [ ] **NOT YET PERFORMED** — Status item icon adapts to light and dark menu bars (template image).
- [ ] **NOT YET PERFORMED** — VoiceOver: popover controls expose labels (status, arrangement preview, preset grid, undo/settings/quit buttons).
- [ ] **NOT YET PERFORMED** — Repeat all four arrangements with the *external* monitor as primary: primaries stay put, the built-in display is the one that moves, results stay within 1 pt.
- [ ] **NOT YET PERFORMED** — Session-only configuration (when "permanent" is off) disappears on logout/restart as CoreGraphics defines `forSession`.
- [ ] **NOT YET PERFORMED** — Diagnostics "copy" produces a complete plain-text report on the pasteboard (app version, macOS version, state, displays, preferences JSON).

## Known limitations

- Automated tests cover pure layers plus configuration/rollback through
  injected effects, AppState, monitoring event delivery and bridge ABI checks.
  Actual display mutation, real hotkey delivery, login-item behavior and
  VoiceOver speech remain separate hardware/manual gates.
- Rollback is exercised with injected effects, including partial rotation;
  it has not been triggered against real hardware.
- Launch at Login via `SMAppService.mainApp` requires the app to run from a
  stable location (e.g. /Applications); running from DerivedData works but is
  not a realistic login-item scenario.
- No code coverage data was collected (`gatherCoverageData: false` in the
  scheme).
