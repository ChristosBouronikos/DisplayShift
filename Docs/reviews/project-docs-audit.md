# DisplayShift — Project & Docs Release Audit

**Scope (read-only):** `project.yml`, `DisplayShift.xcodeproj/project.pbxproj` and its shared scheme, `Resources/Info.plist`, `Resources/Assets.xcassets`, `Scripts/build.sh`, `Scripts/package.sh`, `Scripts/make_icon.swift`, `.gitignore`, `README.md`, `ARCHITECTURE.md`, `DEVELOPMENT.md`, `PRIVACY.md`, `CHANGELOG.md`, `LICENSE`, `Docs/img/*.svg`. Source files under `App/`, `Models/`, `Engine/`, `Services/`, `Views/`, `Tests/` were **not** audited for correctness; they were only grepped to verify documentation claims and spec constraints.

**Method limits:** no `xcodegen`, `xcodebuild`, `git` mutations, or builds were run. Toolchain claims therefore cannot be confirmed by execution. Allowed read-only checks used: `ls`, `stat`, `find`, `grep`, `file`, `plutil -lint`, JSON/XML parse. Several targets were changing while this audit ran (see "Concurrent work" below); those items are reported as **status**, not as defects of half-done work.

**Overall:** no BLOCKER. Three MAJOR documentation/config issues ( Xcode version prerequisite, stale generated project vs. new test files, and two stale target-source descriptions). Everything else is MINOR/NIT. The app configuration, signing story, and privacy claims are substantially honest.

---

## 0. Concurrent work observed (do not judge as finished)

| Item | Observed state | Evidence |
|---|---|---|
| `project.pbxproj` regenerated while auditing | `project.yml` mtime `01:55:50`, `project.pbxproj` mtime `01:55:53` (pbxproj newer) | `stat` |
| AppIcon added while auditing | `Scripts/make_icon.swift` mtime `01:59:12`; `AppIcon.appiconset/` mtime `01:58–01:59`; directory is untracked in Git | `stat`, `git status --short` |
| Two new test files added after last generation | `Tests/GlobalHotkeyServiceTests.swift` mtime `01:59:50`, `Tests/DisplayConfigurationServiceTests.swift` mtime `02:00:08`; both untracked; neither appears in the current pbxproj | `stat`, `git status --short`, `pbxproj:181-192, 359-370` |
| `make_icon.swift` is not executable | `-rw-r--r--`, but its documented invocation is `swift Scripts/make_icon.swift`, so this is harmless | `ls -l Scripts`, `Scripts/make_icon.swift:10-11` |

---

## 1. Target / build correctness

### 1.1 Manifest (`project.yml`)

| Requirement | Status | Evidence |
|---|---|---|
| App + hosted unit-test targets | ✅ | `project.yml:21-22` (`type: application`), `:43-45` (`type: bundle.unit-test`), `:48-49` dependency on app target |
| macOS 13.0 deployment | ✅ | `project.yml:6-7` (`options.deploymentTarget.macOS: "13.0"`) and `:13` (`MACOSX_DEPLOYMENT_TARGET: "13.0"`) |
| Debug + Release | ✅ (Xcode defaults) | `project.yml:10-18` `settings.base`; no explicit `configs` block, so XcodeGen emits standard Debug/Release — confirmed in `pbxproj:588-615` (app, project, test config lists each have Debug + Release) |
| Scheme with a Test action | ✅ | `project.yml:55-73` (`test:` at `:63-67`); generated `DisplayShift.xcscheme:41-71` has `<TestAction>` with `DisplayShiftTests` testable and `skipped = "NO"` |
| Ad-hoc signing | ✅ | `project.yml:14-16` (`CODE_SIGN_IDENTITY: "-"`, `CODE_SIGN_STYLE: Manual`, empty team); mirrored in `pbxproj:415-419` and `:513-517` (project-level, inherited by targets) |
| Source globs cover all code | ✅ | `project.yml:24-30` lists `App`, `Models`, `Engine`, `Services`, `Views`, `Resources` (with `Info.plist` excluded at `:31-32`); `:46-47` lists `Tests`. Every Swift file currently on disk is under one of these paths |
| No third-party dependencies | ✅ | No `packages`/`dependencies` keys in `project.yml`; `pbxproj:241-242, 259-260` have empty `packageProductDependencies` |
| Icon wiring | ✅ (manifest does not need an explicit key) | `pbxproj:446` and `:551` set `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon` in the app target's Debug/Release. This is XcodeGen's automatic macOS-application preset, not a manual edit — verified against XcodeGen's `SettingPresets/Product_Platform/application_macOS.yml` (`ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`) |

### 1.2 Generated project (`project.pbxproj`)

- Contains both products: app at `pbxproj:84, 247-264`, test bundle at `:99, 229-246`.
- All 34 non-test Swift files plus `Assets.xcassets` are present in the app target's Sources/Resources phases (`:316-358`, `:305-313`); no orphan file references were found.
- Test target currently contains only 5 files (`:359-370`): `ArrangementDetectorTests`, `DisplayLayoutEngineTests`, `GeometryValidatorTests`, `PreferencesTests`, `TestDoubles`. The two newer test files listed in §0 are absent. This is a **transient in-flight state** but exposes a real workflow hazard — see **MAJOR-2**.
- Deployment target 13.0 at `:431` and `:535`; versions at `:448, 456, 553, 561` (`1`, `0.1.0`); test host at `:476, 581`; ad-hoc/manual signing and `ENABLE_TESTABILITY = YES` at `:449, 520, 554`.
- Object format: `objectVersion = 77` (`:6`), `preferredProjectObjectVersion = 77` (`:293`), `LastUpgradeCheck = 1600` (`:272`). XcodeGen maps objectVersion 77 to `.xcode16_0` (upstream `Sources/ProjectSpec/ProjectFormat.swift`), so the project is an **Xcode 16-format** project — see **MAJOR-1**.

### 1.3 Icon asset status

- `Resources/Assets.xcassets/Contents.json:1-6` is valid JSON; `AppIcon.appiconset/Contents.json` is valid JSON with 10 correctly paired idiom/scale/size entries (16/32/128/256/512 at 1x and 2x).
- All 10 PNGs exist and match their declared pixel sizes; `file` reports 8-bit RGB (no alpha), e.g. `icon_16.png` 16×16 and `icon_512@2x.png` 1024×1024.
- `Scripts/make_icon.swift` writes exactly these 10 renditions (`:523-546`) and the same `Contents.json` (`:441-511`); it uses only Foundation/CoreGraphics/ImageIO/UTType (`:21-24`).
- No build was run, so `CFBundleIconName` in the *compiled* Info.plist cannot be inspected. The source plist has no such key (see **NIT-1**).

---

## 2. Info.plist

| Check | Status | Evidence |
|---|---|---|
| Valid plist | ✅ | `plutil -lint Resources/Info.plist` → `OK` |
| `LSUIElement` | ✅ | `Resources/Info.plist:23-24` (`<true/>`) |
| Bundle identifier | ✅ | `:9-10` uses `$(PRODUCT_BUNDLE_IDENTIFIER)`; resolved to `com.displayshift.DisplayShift` by `project.yml:36` / `pbxproj:457, 562` |
| Versions | ✅ | `:17-20` — `CFBundleShortVersionString` `0.1.0`, `CFBundleVersion` `1`; matches `project.yml:39-40` and `pbxproj:448, 456, 553, 561` |
| Min system version | ✅ | `:21-22` `$(MACOSX_DEPLOYMENT_TARGET)` → 13.0 |
| Executable/package type/HiDPI/copyright | ✅ | `:7-8`, `:15-16`, `:25-28` |
| `CFBundleIconName` | ⚠️ | Absent from the source plist; actool normally injects it when `ASSETCATALOG_COMPILER_APPICON_NAME` is set. Unverified without a build — **NIT-1** |

---

## 3. Scripts

| Check | `build.sh` | `package.sh` |
|---|---|---|
| `set -euo pipefail` | ✅ `:9` | ✅ `:16` |
| Correct project/scheme names | ✅ `PROJECT="DisplayShift.xcodeproj"` `:14`, `-scheme DisplayShift` `:44` | ✅ `:21`, `:67` |
| Correct derived-data path / artifact path | ✅ `build/Build/Products/<config>/DisplayShift.app` `:15, 53-58, 65-66` | ✅ `:22-24, 76-85, 89-93` |
| Ad-hoc flags | ✅ `:49-51` | ✅ `:72-74`, plus `codesign --force --deep --sign -` `:98` |
| xcodegen staleness check | ⚠️ `:31` compares only `project.yml` vs `pbxproj` | ⚠️ `:52` same |
| Error handling | ✅ tool checks `:19-27`, missing artifact check `:54-57` | ✅ tool check `:45-48`, fallback product path `:77-80`, missing artifact `:81-84`, version read `:104-109` |
| Gatekeeper | ✅ explicitly forbids weakening in header `:5-7`; no `spctl`/`xattr` mutations | ✅ header `:9-10`; only `codesign --verify --deep --strict` `:99` |
| DMG logic | n/a | ✅ `hdiutil create -volname DisplayShift -format UDZO` at `:113-122`; name uses version read from the packaged app (`:104, 114`) |
| Signature of DMG container | n/a | ⚠️ DMG is created but never signed — see **MINOR-3** |

`build.sh` builds both configurations but does **not** run tests; that is consistent with DEVELOPMENT.md, which gives a separate `xcodebuild test` command (`DEVELOPMENT.md:87-101`). `Scripts/make_icon.swift` is a source-only generator (not part of either build script), documented at `:10-11`.

---

## 4. Spec-constraint violations

| Constraint | Finding | Evidence |
|---|---|---|
| No third-party dependencies / no network / fully offline | ✅ No violation found. Imports across all Swift files are Foundation, AppKit, SwiftUI, Combine, CoreGraphics, Carbon.HIToolbox, ServiceManagement, os, XCTest, ImageIO, UniformTypeIdentifiers (Apple only). No `URLSession`, `URLRequest`, sockets, or network framework usage. PRIVACY.md:8-10 claim is consistent with source | `grep` over `App/ Models/ Engine/ Services/ Views/ Tests/ Scripts/`, `project.yml:10-18`, `pbxproj:241-242, 259-260` |
| No periodic polling | ✅ No `Timer`. `DisplayConfigurationService.swift:255-280` is a bounded, fixed-attempt verification (`for attempt in 0..<Self.verificationAttempts` with `Thread.sleep` only between attempts) — a bounded post-change wait, not periodic polling. `AppState.swift:507-515` and `DisplayInformationView.swift:138` use one-shot `Task.sleep` for UI messages | `grep` for `Timer`, `sleep`, loops; `ARCHITECTURE.md:237-249` |
| No AppleScript / UI scripting / System Settings automation | ✅ None found | `grep` for `AppleScript`, `osascript`, `System Events` |
| No permission demands | ✅ None found. `RegisterEventHotKey` (`Services/GlobalHotkeyService.swift:63`), `SMAppService` (`Services/LaunchAtLoginService.swift:15-19`), and `CGConfigureDisplayOrigin` (`Services/DisplayConfigurationService.swift:68`) are used directly. All `accessibility*` hits are SwiftUI labels/support, not entitlement requests | `grep` for `requestAccess`, `Authorization`, `Accessibility`, `InputMonitoring`, `ScreenRecording`, `admin` |
| No analytics/telemetry/persistent diagnostic logging | ✅ No analytics or telemetry code. OSLog is used with subsystem `app.displayshift` in 8 files (e.g. `Services/DisplayConfigurationService.swift:38`, `Services/DiagnosticsService.swift:18`); reports are in-memory and copied only on explicit action (`DiagnosticsService.swift:11-13, 30-65`). No app-owned log files | `grep`, `PRIVACY.md:21-32` |
| LSUIElement | ✅ | `Resources/Info.plist:23-24` |
| semver 0.1.0 | ✅ consistent in `project.yml:39`, `pbxproj:456, 561`, `Info.plist:18`, `README.md:11`, `CHANGELOG.md:12` | — |
| Never weaken Gatekeeper | ✅ scripts and docs explicitly forbid it | `build.sh:5-7`, `package.sh:9-10`, `README.md:311-312`, `DEVELOPMENT.md:284-285` |

Note: `DEVELOPMENT.md:10` suggests `sudo xcodebuild -license accept` for **toolchain setup**; this is not an app runtime permission demand.

---

## 5. Docs accuracy (claim-by-claim)

### README.md

| Claim | Verdict | Evidence |
|---|---|---|
| `LSUIElement`, no Dock icon; only origins changed; guarded transaction with rollback | ✅ True | `Info.plist:23-24`; `ARCHITECTURE.md:141-185`; `Services/DisplayConfigurationService.swift:232-248, 284-304` |
| "nothing is stored or sent anywhere" (`:21`) | ⚠️ Ambiguous/false as written — preferences *are* stored locally | `PRIVACY.md:14-16`; `Models/DisplayPreferences.swift:93`; see **MINOR-4** |
| Seven connection states (`:31-37`) | ✅ True | `Models/ConnectionState.swift:3-27` defines exactly those seven |
| Architecture / DI / pure engine description (`:81-148`) | ✅ Consistent with source and `ARCHITECTURE.md` | `ARCHITECTURE.md:8-88` |
| Hotkeys ⌃⌥D/S/H/V/Z, re-record, disable, duplicate check | ✅ Present in code and CHANGELOG | `CHANGELOG.md:47-54`; `Services/GlobalHotkeyService.swift` |
| "Xcode 15 or newer (developed against Xcode 27.2)" (`:267-269`) | ❌ Prereq too low for the generated project format | `pbxproj:6, 293`; see **MAJOR-1**. The "developed against Xcode 27.2" part cannot be verified locally (no build/toolchain invocation) |
| Build/test commands (`:272-302`, `:372-376`) | ✅ Commands match real project/scheme names and script behavior; **not executed** in this audit | `build.sh:14, 42-51`; `xcscheme:41-71` |
| Ad-hoc signing / Developer ID + notarization flow, "Never disable Gatekeeper" (`:304-353`) | ✅ Honest and complete; note the hardened-runtime line (`:349-351`) correctly describes current setting as `NO` | `project.yml:17`, `pbxproj:420, 518`, `package.sh:9-10, 97-100` |
| "test suite ... covering the pure logic" (`:355-371`) | ✅ 5 test files exist in the current pbxproj; 2 more just added (see §0). Command is valid; tests **not run** here | `pbxproj:359-370`; `Tests/` |
| "observed results recorded in TESTING.md" (`:381`) | ❌ File does not exist | see **MINOR-1** |
| Project layout (`:383-420`) | ⚠️ `Scripts/` lists only `build.sh, package.sh` — `make_icon.swift` is now present; `Resources/` says "asset catalogue" without naming AppIcon (in-flight) | `Scripts/make_icon.swift`; see **MINOR-5** |
| "targets under 50 MB of idle memory", "effectively no idle CPU" (`:36-37`) | ⚠️ Aspirational/unmeasured (the same doc says "targets" for memory). No profiling artifacts in repo | `ARCHITECTURE.md:269-276`; **NIT-3** |
| Roadmap honesty marker "not yet implemented — direction, not commitments" (`:435`) | ✅ Good honesty marker | — |
| Privacy summary (`:446-452`) | ✅ Consistent with PRIVACY.md | — |

### PRIVACY.md

| Claim | Verdict | Evidence |
|---|---|---|
| No collection/transmission/sale, no network, no update checker/crash reporter/analytics/telemetry (`:3-10`) | ✅ No contradicting code found | source grep; `README.md:448-449` |
| Preferences in `UserDefaults` under `com.displayshift.preferences`, nothing else stored (`:14-19`) | ✅ True; Undo snapshot in memory only | `Models/DisplayPreferences.swift:93`, `Models/DisplaySnapshot.swift`, `Services/PreferencesService.swift:19-25` |
| OSLog subsystem `app.displayshift`, no exported/uploaded log files (`:21-25`) | ✅ True | 8 `Logger(subsystem: "app.displayshift", …)` sites; `DiagnosticsService.swift:11-13` |
| Diagnostics report contents "display IDs, names, sizes, origins, connection state" (`:29-32`) | ⚠️ Incomplete, not false: the report also includes preferences JSON (including hotkeys/alignment), persistent IDs, pixel size, refresh rate, scaling, rotation, app/OS versions and timestamp. Still in-memory and copy-only | `Services/DiagnosticsService.swift:30-53, 69-107`; **MINOR-2** |
| No Accessibility / Screen Recording / Input Monitoring / Full Disk Access / admin (`:34-46`) | ✅ True; SwiftUI accessibility labels are not permission requests | source grep; `Services/GlobalHotkeyService.swift:7-9, 63` |
| Launch at login via `SMAppService`, local only (`:51-56`) | ✅ True | `Services/LaunchAtLoginService.swift:7-40` |

### DEVELOPMENT.md

| Claim | Verdict | Evidence |
|---|---|---|
| Prerequisites Xcode 15+, developed against Xcode 27.2 (`:8-11`) | ❌ Xcode 15 prerequisite invalid for objectVersion 77 project | **MAJOR-1** |
| "Regenerating overwrites the project file ... put changes in project.yml" (`:33-36`) | ✅ True; scripts follow the same rule | `build.sh:29-36`, `package.sh:50-60` |
| `project.yml` defines app sources `App, Models, Engine, Resources` (`:40-41`) | ❌ Omits `Services` and `Views` | `project.yml:24-30`; **MAJOR-3** |
| Hosted test target, scheme, ad-hoc signing, macOS 13.0, Swift 5 (`:42-45`) | ✅ True | `project.yml:43-73`, `:7, 12, 14-16` |
| Build/test commands and artifact paths (`:47-101`) | ✅ Match scripts and scheme; tests not executed here | `build.sh:15, 40-66`; `xcscheme` |
| "Do not report these as passing unless you ran them and saw them pass" (`:113`), "Never mark an item as passed without having observed it" (`:220`) | ✅ Excellent honesty markers | — |
| Test inventory (`:103-111`) | ⚠️ Does not mention the two newly added test files (in-flight) | §0 |
| "XcodeGen sources are listed explicitly in project.yml" (`:117`) | ⚠️ Wording: they are directory-level paths, not explicit file lists | `project.yml:24-30`; **MINOR-6** |
| "record results in TESTING.md" (`:218-221`, `:277-278`) | ⚠️ File absent | **MINOR-1** |
| Release checklist (`:264-296`) | ✅ Accurate and safe; note no `v0.1.0` tag exists yet despite CHANGELOG calling 0.1.0 a release (`git tag -l` empty) | `CHANGELOG.md:12-14`; **NIT-4** |

### ARCHITECTURE.md

- `:8-88` layering, DI, and `LSUIElement` claims match source.
- `:80-85` repeats the incorrect "app target currently lists `App`, `Models`, `Engine`, and `Resources`" statement — **MAJOR-3**.
- `:141-185` transaction description matches `Services/DisplayConfigurationService.swift`; `:237-249` "no timer and no polling" is compatible with the bounded verification loop.
- `:269-276` performance claims are targets, not measurements — **NIT-3**.

### CHANGELOG.md / LICENSE / diagrams

- `CHANGELOG.md:12-77` has a 0.1.0 section dated 2026-11-30 with a Known limitations subsection (`:69-77`) — honest. "First public, source-only release" (`:14`) is a distribution claim not verifiable locally; no tag/artifact is present — **NIT-4**.
- `LICENSE:1-3` originally a permissive license, © 2026 Christos Bouronikos; the file has since been replaced with the official GNU GPL-3.0 text, as now described in `README.md`.
- All five `Docs/img/*.svg` parse as XML and are referenced by `README.md:43-44, 54`.

---

## 6. Findings table

| # | Severity | File:line | Issue | Suggested one-line fix |
|---|---|---|---|---|
| MAJOR-1 | MAJOR | `README.md:267-269`; `DEVELOPMENT.md:8-11`; `project.yml:3-8`; `pbxproj:6, 272, 293` | Docs say Xcode 15+ is enough, but the generated project is objectVersion 77 (XcodeGen format `.xcode16_0`), which Xcode 15 cannot reliably open | Change both prerequisites to "Xcode 16 or newer", or add `options.projectFormat: xcode15_3` to `project.yml` if Xcode 15 support is intended |
| MAJOR-2 | MAJOR (transient/in-flight) | `Tests/GlobalHotkeyServiceTests.swift`, `Tests/DisplayConfigurationServiceTests.swift` (newer than `pbxproj:181-192, 359-370`); `build.sh:31`; `package.sh:52`; `project.yml:47` | Two new test files are not in the current pbxproj, and the scripts' staleness checks compare only `project.yml` vs pbxproj, so a plain build/test silently omits them | After other agents finish, run `xcodegen generate` once (or make the staleness check also compare source mtimes) before any release build |
| MAJOR-3 | MAJOR (docs) | `DEVELOPMENT.md:40-41`; `ARCHITECTURE.md:80-85` vs `project.yml:24-30` | Both docs claim the app target lists only `App`, `Models`, `Engine`, `Resources`; it actually lists `Services` and `Views` too | Change both lists to "App, Models, Engine, Services, Views, Resources" |
| MINOR-1 | MINOR | `README.md:381`; `DEVELOPMENT.md:220, 278` | `TESTING.md` is referenced as holding observed manual-test results but does not exist | Create `TESTING.md`, or reword to "record results in a new TESTING.md" |
| MINOR-2 | MINOR | `PRIVACY.md:29-32` vs `Services/DiagnosticsService.swift:30-53, 69-107` | Diagnostics report description omits preferences JSON, persistent IDs, pixel size, refresh/scaling/rotation, app/OS versions and timestamp | Expand the parenthetical list to match `reportText()` |
| MINOR-3 | MINOR | `package.sh:113-123`; `README.md:344-346` | README calls the `--dmg` artifact "ad-hoc signed", but only the app inside is signed; the DMG container itself is never codesigned | Say "contains an ad-hoc-signed app; the DMG itself is unsigned" (or sign the DMG) |
| MINOR-4 | MINOR | `README.md:21` vs `PRIVACY.md:14-16`, `Models/DisplayPreferences.swift:93` | "nothing is stored or sent anywhere" conflicts with local `UserDefaults` preference storage | Reword to "nothing is sent anywhere; preferences stay on this Mac" |
| MINOR-5 | MINOR (in-flight) | `README.md:416`; `DEVELOPMENT.md:128` vs `Scripts/make_icon.swift:1` | `Scripts/` inventory omits the newly added `make_icon.swift` | Add `make_icon.swift  # regenerates AppIcon.png set` to both layout blocks |
| MINOR-6 | MINOR | `DEVELOPMENT.md:117` | Says sources "are listed explicitly" in project.yml; they are directory-level paths/globs | Change to "are listed by directory in project.yml" |
| NIT-1 | NIT | `Resources/Info.plist:1-30`; `pbxproj:446, 551` | `CFBundleIconName` absent from source plist; actool normally injects it, but no build was available to confirm | Inspect the built app's Info.plist; optionally add `CFBundleIconName = $(ASSETCATALOG_COMPILER_APPICON_NAME)` |
| NIT-2 | NIT | `README.md:5-9` | Shields.io badges fetch remote images at render time; not an app-network violation, but "fully offline" can be misread | No action needed, or note that badges are documentation-only |
| NIT-3 | NIT | `README.md:36-37`; `ARCHITECTURE.md:269-276` | "effectively no idle CPU" and "under 50 MB idle memory" are unmeasured claims | Add measured numbers with method or label them explicitly as targets |
| NIT-4 | NIT | `CHANGELOG.md:12-14`; `DEVELOPMENT.md:293-294` (`git tag -l` empty) | 0.1.0 is described as a release but no `v0.1.0` tag or packaged artifact exists in the repo | Tag the release when publishing, or say "planned source-only release" until then |

**No BLOCKER findings.** No third-party dependency, network call, AppleScript/UI scripting, permission demand, or Gatekeeper-weakening operation was found in any audited file.

---

## 7. What's solid

- **Target structure is correct and complete in the manifest:** app + hosted test target, scheme with a real Test action, Debug/Release, macOS 13.0, ad-hoc/manual signing, all six source directories plus Resources and Tests (`project.yml:20-73`, `xcscheme:41-71`).
- **`Info.plist` is clean:** parses with `plutil`, `LSUIElement` is true, bundle ID and 0.1.0/build 1 versions agree with the manifest and pbxproj (`Info.plist:9-24`).
- **Icon is properly wired and generated:** XcodeGen's macOS app preset supplies `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon` (`pbxproj:446, 551`), and the AppIcon set contains 10 valid opaque PNGs at correct sizes with matching JSON.
- **Scripts are disciplined:** both use `set -euo pipefail`, correct project/scheme names, ad-hoc flags, tool and artifact checks; packaging verifies the signature and derives the DMG name from the bundle version; neither weakens Gatekeeper (`build.sh:9-71`, `package.sh:16-135`).
- **Privacy and honesty markers are strong:** PRIVACY's no-permission claim is backed by source; DEVELOPMENT explicitly says not to report unrun tests or unobserved manual checks (`DEVELOPMENT.md:113, 220`); README labels its roadmap as not implemented (`README.md:435`); CHANGELOG has a Known limitations section (`CHANGELOG.md:69-77`).
- **Spec constraints hold:** no third-party deps, no network, no telemetry, no AppleScript, no periodic polling, no privilege/permission escalation; all five SVG diagrams parse and are referenced.
