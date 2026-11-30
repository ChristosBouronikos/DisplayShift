# Build & Distribution Bug Hunt — DisplayShift

Scope: BUILD/DISTRIBUTION integrity and DOC HONESTY only. Read-only audit;
no source changes. Evidence from `project.yml`, the generated
`DisplayShift.xcodeproj/project.pbxproj`, `Resources/Info.plist`,
`Scripts/build.sh`, `Scripts/package.sh`, README/DEVELOPMENT/ARCHITECTURE/
PRIVACY/TESTING/CHANGELOG, LICENSE, and all five `Docs/img/*.svg`.

## Findings (severity-ranked)

| # | Severity | Location | Consequence | Minimal fix |
|---|----------|----------|-------------|-------------|
| 1 | High | `README.md:107-112`, `CHANGELOG.md:14`, `PRIVACY.md:58-60`, `Scripts/package.sh` (whole) | GPL-3.0 in a **private** repo: conveying the ad-hoc `.app`/DMG to friends without the Corresponding Source + license text violates GPL §6; recipients have no way to obtain source from a private repo. Docs do not warn. | Document the obligation in README/DEVELOPMENT; either publish source or ship a source tarball alongside the binary; include `LICENSE` in the bundle. |
| 2 | High | `Resources/Info.plist:27-28` | `NSHumanReadableCopyright` = "Copyright © 2026 DisplayShift. All rights reserved." conflicts with GPL grant and with the author attribution used everywhere else (LICENSE/README/AboutView: "Copyright (C) 2026 Christos Bouronikos"). | Set to "Copyright © 2026 Christos Bouronikos. Licensed under GPL-3.0." |
| 3 | High | `Resources/` (no LICENSE), `project.yml:24-32` | Shipped `.app` contains no license text, so the GPL notice is absent from the distributed artifact (GPL §4/§6). | Copy `LICENSE` into `Resources/` (XcodeGen then bundles it) or add a Copy-Files phase. |
| 4 | Medium | `Scripts/build.sh:31`, `Scripts/package.sh:52` | Regeneration gate `[ project.yml -nt pbxproj ]` is mtime-based and unreliable on fresh clones (checkout sets mtimes arbitrarily); can skip a needed regenerate or force a spurious one. | Always run `xcodegen generate` (idempotent), or gate on a content hash. |
| 5 | Medium | `PRIVACY.md:58-60` | "raise an issue in the project repository" is not actionable for a private repo / external users. | Provide a real contact channel or make the repo public. |
| 6 | Medium | `CHANGELOG.md:14` | Claims "First public, source-only release" while the repository is private. | Reword to "source-only release (private repository)" or publish. |
| 7 | Medium | Ad-hoc signature (verified) | `spctl --assess` rejects the built app (observed: `build/Debug/DisplayShift.app: rejected`); Gatekeeper will block downloads. Expected for prototype but is a real distribution blocker; already documented in DEVELOPMENT.md. | Developer ID Application cert + hardened runtime + notarization + staple (steps already in DEVELOPMENT.md §Code signing). |
| 8 | Low | `README.md:83` vs `DEVELOPMENT.md:7-9` | README says "Xcode 16+" while DEVELOPMENT says developed against Xcode 27.2. Not false (16 ≤ 27) but imprecise; readers may expect 16 to suffice. | Align wording ("Xcode 16 or newer; developed/tested on Xcode 27.2"). |
| 9 | Low | `Info.plist:27-28` "All rights reserved" | Contradicts GPL; same root cause as #2. | Fixed by #2. |

## 1. Build integrity

**Sources.** `project.yml:24-30` lists `App`, `Models`, `Engine`, `Services`,
`Views`, `Resources` (excluding `Info.plist`); `Tests` for the test target.
Cross-check against `DisplayShift.xcodeproj/project.pbxproj`: all 45 Swift
sources (5 App + 3 Engine + 9 Models + 8 Services + 11 Views + 9 Tests) have
file references and appear in the Sources build phases. `Assets.xcassets` is
referenced (`pbxproj:34,79,172,321`) and compiled via the Resources phase.
No missing or orphaned source references observed.

**Deployment target.** `project.yml:6-7,13` and `pbxproj` (`MACOSX_DEPLOYMENT_TARGET = 13.0`
in both Debug/Release project + target configs) and `Info.plist:21-22`
(`LSMinimumSystemVersion = $(MACOSX_DEPLOYMENT_TARGET)`) all agree on 13.0.

**LSUIElement.** `Resources/Info.plist:23-24` sets `<true/>`. Verified present.

**Icon wiring.** `project.yml:42` `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`;
`pbxproj` repeats it in both target configs; `Contents.json` lists all 10
macOS icon sizes with matching filenames, and every referenced PNG exists in
`Resources/Assets.xcassets/AppIcon.appiconset/`. Icon set is complete.

**Signing.** `CODE_SIGN_IDENTITY: "-"`, `CODE_SIGN_STYLE: Manual`,
`DEVELOPMENT_TEAM: ""`, `ENABLE_HARDENED_RUNTIME: NO` in both project.yml and
pbxproj. Ad-hoc as documented. Verified on the built binary:
`codesign -dv build/Debug/DisplayShift.app` → `Signature=adhoc`,
`TeamIdentifier=not set`, `flags=0x2(adhoc)`.

**Scheme test action.** `DisplayShift.xcscheme` TestAction
`buildConfiguration = "Debug"`, testable `DisplayShiftTests`, macro-expansion
the app target. `gatherCoverageData` not set (defaults off), consistent with
TESTING.md's "No code coverage data was collected". `ENABLE_TESTABILITY: YES`
on the app target (pbxproj) supports `@testable import`.

**Clean-machine build risks.** `build.sh` requires `xcodegen` and `xcodebuild`
on PATH (checked). No other dependencies. `SWIFT_VERSION: 5.0` matches a
stock Xcode 16+ toolchain. One caveat: the scripts assume the committed
`.xcodeproj` is present; on a fresh clone where it is missing, `build.sh`
regenerates it (package.sh only if stale/missing). Both call `xcodegen generate`
with no `--spec`, relying on the default `project.yml` in CWD — fine when run
from repo root (both `cd "$ROOT"` first).

## 2. Scripts

**build.sh** builds Debug then Release into `$ROOT/build` (derived data),
checks the expected `.app` path exists, `set -euo pipefail`. Commands:
`xcodebuild -project … -scheme DisplayShift -configuration … -derivedDataPath build
… build CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=""`.
Products land at `build/Build/Products/{Debug,Release}/DisplayShift.app`,
matching DEVELOPMENT.md:58-61 and README:90. No command observed that would
fail on macOS 27.2 / xcodegen 2.48.

**package.sh** builds Release, `ditto`s into `build/package/DisplayShift.app`,
re-signs `codesign --force --deep --sign -`, verifies with
`codesign --verify --deep --strict --verbose=2`, reads version via
PlistBuddy, optionally creates `build/DisplayShift-<version>.dmg` with
`hdiutil create -volname DisplayShift -srcfolder … -ov -format UDZO`.
Paths in DEVELOPMENT.md §Code signing (`build/package/DisplayShift.app`,
`build/DisplayShift-0.1.0.dmg`) match the script output. The DMG is not signed
or verified by the script (consistent with the documented "ad-hoc artifact"
caveat), and `--dmg` produces an unsigned DMG that must be rebuilt for
notarization.

**Regeneration gate** (both scripts): `[ ! -d "$PROJECT" ] || [ project.yml -nt "$PROJECT/project.pbxproj" ]`.
Fragile (finding #4). `build.sh` checks `xcodegen` presence before use;
`package.sh` checks only when regeneration is needed.

**Determinism.** Neither script pins tool versions or uses a lockfile; output
depends on the installed Xcode/xcodegen. Acceptable for this project but not
reproducible across machines. `build/` is gitignored (`.gitignore:5`), so
artifacts are not committed.

## 3. Distribution legality

- **GPL-3.0 + private repo.** The repo is private, yet README/CHANGELOG describe a
  "public, source-only release" and the app is GPL-3.0. Conveying the binary to
  friends without the Corresponding Source (GPL §6) is a license violation;
  neither README, DEVELOPMENT, nor PRIVACY warns about this (finding #1).
- **License text in binary.** `Resources/` contains only `Info.plist` and the
  asset catalog — no `LICENSE` — so the shipped `.app` carries no GPL notice
  (finding #3).
- **Copyright mismatch.** `Resources/Info.plist:27-28` attributes copyright to
  "DisplayShift … All rights reserved", while LICENSE/README/AboutView attribute
  it to "Christos Bouronikos" (finding #2).
- **Ad-hoc signing / Gatekeeper.** Observed `spctl --assess` → `rejected` on the
  ad-hoc build. DEVELOPMENT.md documents the Developer ID + notarization path
  (hardened runtime, `xcrun notarytool`, `stapler`) correctly, including the
  `ENABLE_HARDENED_RUNTIME` toggle. This is a known limitation, not a defect,
  but it blocks distribution as-is (finding #7).
- **Appropriate Legal Notices.** `Views/AboutView.swift` does display the GPL
  v3.0 + copyright notice, satisfying the interactive-UI notice for the in-app
  About tab.

## 4. Docs honesty

- **Test counts.** TESTING.md claims 145 tests across 9 suites; `grep -c 'func test'`
  over `Tests/*Tests.swift` yields exactly 145 with identical per-suite counts
  (ArrangementDetector 18, DisplayConfigurationService 21, DisplayLayoutEngine 19,
  EngineEdgeCase 19, GeometryValidator 17, GlobalHotkeyService 13, Preferences 26,
  UndoAndRemember 12). Verified accurate.
- **Hardware smoke test.** TESTING.md's automated smoke (launch, idle CPU/memory,
  no OSLog errors, arrangement untouched, clean quit) is recorded with real
  numbers; the manual hardware checklist is explicitly marked "NOT YET PERFORMED".
  No invented results. Consistent.
- **Version.** `project.yml` (MARKETING_VERSION 0.1.0, CURRENT_PROJECT_VERSION 1)
  matches `Resources/Info.plist` (CFBundleShortVersionString 0.1.0,
  CFBundleVersion 1) and AboutView reads them at runtime. Consistent.
- **Permissions/network.** PRIVACY.md claims no Accessibility/Screen Recording/
  Input Monitoring/Full Disk Access/admin rights and no network requests. Code
  grep shows only `SMAppService`, `RegisterEventHotKey`, `CGConfigureDisplayOrigin`,
  and `CGDisplayRegisterReconfigurationCallback` — no permission APIs, no
  networking. Verified accurate.
- **Preferences domain.** PRIVACY.md says stored "under com.displayshift.preferences";
  code uses `UserDefaults.standard` with key `"com.displayshift.preferences"`
  (`Models/DisplayPreferences.swift:109`). Slightly imprecise wording (key vs.
  suite), not a bug.
- **Broken links.** README links to TESTING.md, DEVELOPMENT.md, ARCHITECTURE.md,
  LICENSE, and the five SVGs under `Docs/img/`; all resolve. SVG relative paths
  (`Docs/img/…`) are correct for GitHub rendering of the root README.
- **Copyright/license.** Inconsistent holder string (finding #2); "All rights
  reserved" conflicts with GPL.
- **Contact path.** Not actionable for a private repo (finding #5).
- **CHANGELOG "public".** Inaccurate for a private repo (finding #6).

## 5. SVG diagrams

All five files under `Docs/img/` are self-contained: only the standard SVG
namespace, an inline `<defs>`/`<marker>` (arrangements-map.svg:5-6), and a system
font stack (`-apple-system, 'Helvetica Neue', Arial, sans-serif`). No `<script>`,
no external `href`/`xlink:href`, no `@import`, no external URLs, no remote
fonts. Internal `url(#map-arrow)` references resolve within the same file.
README references all five with correct relative paths that work in a private
GitHub repo.

## Verified correct (summary)

- `project.yml` lists every source folder; generated `pbxproj` references all
  45 Swift files; no drift observed.
- Deployment target 13.0 consistent across project.yml / pbxproj / Info.plist.
- `LSUIElement = true`; icon wiring complete and all icon files present.
- Ad-hoc signing flags consistent; `spctl` rejection reproduced and documented.
- Scheme builds both targets and runs `DisplayShiftTests` in Debug.
- `build.sh`/`package.sh` paths match DEVELOPMENT.md and README; no command
  observed that fails on this machine.
- Test count 145 matches TESTING.md exactly.
- PRIVACY claims (no network, no permission-gated APIs) match the code.
- All five SVGs self-contained with working internal refs.
- README relative links and image paths resolve.
- GPL header present in all 45 app/test Swift files.

## Top 3 findings

1. **GPL-3.0 distribution gap** (High) — private repo + ad-hoc binary shipped
   with no Corresponding Source or license text; docs do not warn. Fix before
   sharing any build.
2. **Copyright string mismatch / "All rights reserved"** (High) —
   `Resources/Info.plist:27-28` contradicts GPL and the author attribution used
   elsewhere.
3. **No LICENSE in the shipped bundle** (High) — `Resources/` lacks `LICENSE`,
   so the GPL notice never reaches recipients.

Pointer: full evidence and per-area breakdown above in this file.
`Docs/reviews/` already contains prior audits; this report covers only
build/distribution integrity and doc honesty.
