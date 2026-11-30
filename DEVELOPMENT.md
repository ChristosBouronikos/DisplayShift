# Development

Everything needed to build, test, debug, and release DisplayShift from source.

## Prerequisites

- macOS 13 Ventura or later.
- **Xcode 16 or newer.** The prototype was developed against Xcode 27.2
  (Build 27B52). Install the full Xcode app, not just the Command Line Tools,
  and accept the licence (`sudo xcodebuild -license accept`) if you have not
  already.
- **XcodeGen** — the `.xcodeproj` is generated from `project.yml`:

  ```sh
  brew install xcodegen
  ```

- No other dependencies. The app uses only Apple frameworks.

Check the toolchain:

```sh
xcodebuild -version
xcodegen --version
```

## Generate the project

```sh
xcodegen generate
```

This writes `DisplayShift.xcodeproj` from `project.yml`. Regenerate after
changing the manifest — adding a source folder, a target, a build setting, or a
scheme. Regenerating overwrites the project file, so do not hand-edit the
`.xcodeproj`; put changes in `project.yml` instead.

`project.yml` defines:

- the `DisplayShift` app target (sources: `App`, `Models`, `Engine`, `Services`,
  `Views`, `Resources`),
- the hosted `DisplayShiftTests` unit-test target (sources: `Tests`),
- a shared `DisplayShift` scheme that builds both and runs the tests,
- ad-hoc signing (`CODE_SIGN_IDENTITY: "-"`, manual style, empty team),
- deployment target macOS 13.0 and `SWIFT_VERSION: 5.0`.

## Build

The script regenerates the project if it is missing or older than
`project.yml`, then builds Debug and Release:

```sh
Scripts/build.sh
```

Artifacts:

```text
build/Build/Products/Debug/DisplayShift.app
build/Build/Products/Release/DisplayShift.app
```

Run the Release build:

```sh
open build/Build/Products/Release/DisplayShift.app
```

Or build manually with the same flags the scripts use:

```sh
# Debug
xcodebuild -project DisplayShift.xcodeproj -scheme DisplayShift \
  -configuration Debug build \
  CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=""

# Release
xcodebuild -project DisplayShift.xcodeproj -scheme DisplayShift \
  -configuration Release build \
  CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=""
```

Add `-derivedDataPath build` if you want the products in a predictable place
under `build/Build/Products/`. Add `-quiet` to reduce output to warnings and
errors.

## Test

```sh
xcodebuild -project DisplayShift.xcodeproj -scheme DisplayShift test
```

If `xcodebuild` complains that a destination is ambiguous, be explicit:

```sh
xcodebuild -project DisplayShift.xcodeproj -scheme DisplayShift \
  -destination 'platform=macOS' test
```

Or run the tests in Xcode with ⌘U. The test target is hosted by the app, so the
app must build first.

The suite covers the pure logic:

- `DisplayLayoutEngineTests` — origins for all four presets, both primary
  displays, all valid alignments, rounding, and invalid input.
- `ArrangementDetectorTests` — preset detection, custom layouts, unavailable
  states, orientation inference.
- `GeometryValidatorTests` — overlap, gap, adjacency, primary movement, range.
- `PreferencesTests` — defaults, JSON round-trip, partial/legacy payloads,
  isolated `UserDefaults` suite, toggle/swap policy.

Do not report these as passing unless you ran them and saw them pass.

## Project layout

Target structure (XcodeGen sources are listed explicitly in `project.yml`):

```text
DisplayShift/
├── App/                 # App entry point, coordinator, AppState, status item
├── Models/              # Pure value types + service protocols
├── Engine/              # Pure geometry, detection, validation
├── Services/            # CoreGraphics, hotkeys, login item, prefs, monitoring
├── Views/               # SwiftUI popover and settings
├── Resources/           # Info.plist, assets
├── Tests/               # XCTest + doubles
├── Scripts/             # build.sh, package.sh
├── project.yml          # XcodeGen manifest (source of truth)
└── DisplayShift.xcodeproj  # generated — do not hand-edit
```

## Adding code

Keep the dependency direction intact (see
[ARCHITECTURE.md](ARCHITECTURE.md#layers)):

- **Geometry or policy decisions** go in `Engine/`. They must stay pure: no
  AppKit, no SwiftUI, no `CGDisplay` calls, no `UserDefaults`. Take value types
  in, return value types or throw `DisplayConfigurationError`.
- **Value types and protocols** go in `Models/`. Keep them `Codable` and
  `Equatable` where the rest of the code expects it. No hardware handles.
- **Anything that touches the system** — CoreGraphics, Carbon, `SMAppService`,
  `NSWorkspace`, logging, file/Defaults access — goes in `Services/` behind a
  protocol from `Models/ServiceProtocols.swift`. Services are injected, never
  looked up as singletons.
- **State and orchestration** belong in `AppState` (main actor). Views read
  state and send intents; they do not call CoreGraphics.
- **SwiftUI** goes in `Views/`.

If you add a new top-level directory, add it to the target's `sources` in
`project.yml` and regenerate. XcodeGen will not compile files it does not know
about, and the failure mode (missing symbols) is confusing.

Keep `Info.plist`'s `LSUIElement` set to `true`. Without it the app gains a Dock
icon and a main window it was never designed to have.

## Adding tests

- Put tests in `Tests/` and import the app with `@testable import DisplayShift`
  (enabled by `ENABLE_TESTABILITY: YES`).
- **Never use `UserDefaults.standard` in a test.** Construct
  `UserDefaultsPreferencesStore` with a throwaway suite:

  ```swift
  let suiteName = "DisplayShiftTests.\(UUID().uuidString)"
  let defaults = UserDefaults(suiteName: suiteName)!
  defer { defaults.removePersistentDomain(forName: suiteName) }
  let store = UserDefaultsPreferencesStore(defaults: defaults, key: "test")
  ```

- **Use the existing doubles.** `MockDisplayProvider` returns a fixed display
  list and counts reads; `InMemoryPreferencesStore` avoids persistence
  entirely; `TestDisplays.pair(...)` builds a built-in/external pair whose
  frames are exactly the engine's output for a given preset, primary, and
  alignment.
- **Test failure paths, not just the happy path.** Verify that a failed
  configure call cancels, that a mismatched re-read produces
  `.verificationFailed`, and that a second concurrent request is rejected.
- Prefer asserting exact points for engine tests and classifications for
  detector tests. Do not assert on log output or UI strings unless the string is
  the contract.

## Debugging

DisplayShift logs through `OSLog` with subsystem `app.displayshift`. Stream it
while reproducing:

```sh
log stream --predicate 'subsystem == "app.displayshift"' --level debug
```

Look back at recent history instead:

```sh
log show --last 5m --predicate 'subsystem == "app.displayshift"' --info --debug
```

Useful places to start:

- **Menu bar shows "unsupported"** — check the connection state in the popover
  and the display list in Settings → Displays. Mirroring, clamshell, and a
  second external display are all reported explicitly.
- **Preset applies but detection says custom** — compare origins in the
  diagnostic report with the expected values in
  [ARCHITECTURE.md](ARCHITECTURE.md#geometry). A difference larger than 1 point
  is a real mismatch, not a rounding artefact.
- **Shortcut does nothing** — the registration may have failed because another
  app owns the combination. Re-record it in Settings → Keyboard Shortcuts.
- **Change is reverted by macOS** — some configurations are refused or snapped
  back; the transaction reports `.verificationFailed` and attempts one rollback.

Attach the debugger to the running app from Xcode (Debug → Attach to Process)
when you need breakpoints in services.

## Manual hardware test checklist

The unit tests cannot cover real display behaviour. Run this on a MacBook with
one external monitor and record the results — including failures and anything
not tested — in `TESTING.md`. Never mark an item as passed without having
observed it.

**Arrangements**

- [ ] External left: displays side by side, external on the left, vertically
      centered.
- [ ] External right: side by side, external on the right, vertically centered.
- [ ] External above: stacked, external on top, horizontally centered.
- [ ] External below: stacked, external on the bottom, horizontally centered.
- [ ] Top / bottom alignment for horizontal arrangements.
- [ ] Left / right alignment for vertical arrangements.

**Behaviour**

- [ ] The cursor crosses between displays at the shared edge, with no dead zone
      or jump.
- [ ] The primary display does not change (menu bar stays where it was; System
      Settings agrees).
- [ ] Resolution, scaling ("looks like"), refresh rate, HDR, rotation, colour
      profile, and brightness are unchanged.
- [ ] Mirroring is unchanged (and remains unsupported as an input state).
- [ ] Toggle goes horizontal → vertical → horizontal using the preferred or
      last-used presets.
- [ ] Swap reverses positions and keeps the orientation and primary.
- [ ] Undo restores the previous arrangement, including a custom arrangement
      created in System Settings.
- [ ] Hotkeys work while another app is frontmost.
- [ ] A layout changed in System Settings is reflected in the popover.
- [ ] Disconnect and reconnect the external display: the app updates, and no
      preset is applied automatically.
- [ ] Sleep and wake: the app updates without stale state.
- [ ] Clamshell with one external: arrangement controls disabled, no crash.
- [ ] Clamshell with two or more externals: Multiple Externals opens by default;
      selection, dragging, rotation, placement buttons, Apply and Undo work.
- [ ] Mirrored displays: reported as unsupported, no crash.
- [ ] Two external displays plus built-in: Multiple Externals opens by default;
      all displays remain edge-connected, the primary stays fixed, and Undo
      restores all saved positions and requested external rotations.
- [ ] Fullscreen apps and Spaces survive the change without visual corruption.
- [ ] Launch at login works after a logout/login.
- [ ] Settings persist across relaunch; Restore Defaults resets them.
- [ ] Confirmation prompt, direct-click mode, and session-only mode behave as
      described.
- [ ] VoiceOver reads the menu-bar item, presets, and status sensibly.
- [ ] Window positions after a change: note any macOS-driven movement (the app
      never moves windows itself).

## Code signing and notarization

### Distributing GPL-3.0 builds

DisplayShift is GPL-3.0. Section 6 of the licence requires anyone who
conveys a binary to also provide the Corresponding Source under the same
licence, with copyright and licence notices intact. The GitHub repository
is private: before sharing a build, add the recipient to the repository,
make it public, or ship a source archive alongside the binary. A copy of
the licence is bundled inside the app at `Contents/Resources/LICENSE` —
keep it when re-packaging. An ad-hoc build is only practical for personal
use or technical friends who can right-click → Open; use Developer ID and
notarization for general distribution. Never disable Gatekeeper.

The project and both scripts sign with `CODE_SIGN_IDENTITY="-"`, an
**ad-hoc** signature. That is enough for the app to run on the Mac that
built it and is fine for personal use, but it is not a trust identity:
Gatekeeper on another Mac will warn that the app is from an unidentified
developer and may refuse to open it after download, and the signature cannot
be notarized. **Never disable Gatekeeper** or strip quarantine flags to work
around this — if you want other people to run the app, sign it properly.

Sharing the app without Gatekeeper warnings requires an Apple Developer
Program membership and a **Developer ID Application** certificate:

```sh
# 1. Sign the packaged app with a Developer ID identity and hardened runtime.
codesign --deep --force --options runtime \
  --sign "Developer ID Application: Your Name (TEAMID)" \
  build/package/DisplayShift.app

# 2. Build a DMG from that signed app and sign the DMG itself.
hdiutil create -volname DisplayShift \
  -srcfolder build/package/DisplayShift.app \
  -ov -format UDZO build/DisplayShift-0.1.0.dmg
codesign --force --sign "Developer ID Application: Your Name (TEAMID)" \
  build/DisplayShift-0.1.0.dmg

# 3. Submit the signed DMG and wait for the result.
xcrun notarytool submit build/DisplayShift-0.1.0.dmg \
  --keychain-profile "DisplayShiftNotary" --wait

# 4. Staple the notarization ticket to the app and to the DMG.
xcrun stapler staple build/package/DisplayShift.app
xcrun stapler staple build/DisplayShift-0.1.0.dmg
```

Notes:

- The container you submit (ZIP or DMG) must be built from the
  Developer ID–signed app and signed itself; re-signing the app inside an
  existing DMG invalidates it.
- `Scripts/package.sh --dmg` produces a DMG quickly, but that artifact is
  ad-hoc signed and must be rebuilt from a Developer ID–signed app before
  submission.
- `--keychain-profile` refers to credentials stored with
  `xcrun notarytool store-credentials`.
- The hardened runtime must be enabled for notarization
  (`ENABLE_HARDENED_RUNTIME: YES` in `project.yml`; the development default
  is `NO` because ad-hoc local builds do not need it).
- Replace the identity and profile names with your own. Nothing in this
  repository contains a real certificate or credential.

## Release checklist

1. **Bump the version** in both places:
   - `project.yml`: `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION`.
   - `Resources/Info.plist`: `CFBundleShortVersionString` and
     `CFBundleVersion`.
2. **Update `CHANGELOG.md`** — move entries from `[Unreleased]` into a new
   version section with today's date, following Keep a Changelog.
3. **Regenerate and build Release**:
   ```sh
   xcodegen generate
   Scripts/build.sh
   ```
4. **Run the tests** (see above) and the manual checklist. Record real results
   in `TESTING.md`.
5. **Choose a signing path**:
   - *Personal use:* ad-hoc is fine. `Scripts/package.sh` produces a re-signed
     app for this Mac.
   - *Sharing with others:* sign with a Developer ID Application certificate,
     enable the hardened runtime, notarize, and staple. See
     [Code signing and notarization](#code-signing-and-notarization) above. Never
     disable Gatekeeper.
6. **Package**:
   ```sh
   Scripts/package.sh          # app only
   Scripts/package.sh --dmg    # app + DMG
   ```
7. **Smoke-test the packaged artifact** by launching it from
   `build/package/` (or mounting the DMG), not from DerivedData.
8. **Tag the release** in version control, e.g. `git tag -a v0.1.0 -m
   "DisplayShift 0.1.0"`, and attach the DMG if you publish one.

`build/` is ignored by Git; never commit build artifacts or signing material.
