# DisplayShift — UI / UX / Accessibility Audit

**Auditor:** read-only code audit (subagent)
**Date:** 2026-11-30
**Scope:** all 11 files in `Views/`, all 5 files in `App/`, cross-referenced against `Models/DisplayArrangement.swift`, `Models/DisplayPreferences.swift`, and (for verification of spec claims) `Models/DisplayInfo.swift`, `Models/DisplayGeometry.swift`, `Models/ConnectionState.swift`, `Models/DisplayConfigurationError.swift`, `Engine/ArrangementDetector.swift`, `Services/DisplayConfigurationService.swift`, `Services/DisplayDiscoveryService.swift`, `Resources/Info.plist`.

**Presence status:** all 11 Views files and all 5 App files were present on disk at audit time (`Views/AboutView.swift`, `ArrangementControlsView.swift`, `ArrangementSettingsView.swift`, `DisplayInformationView.swift`, `DisplayPreviewView.swift`, `DisplayStatusView.swift`, `GeneralSettingsView.swift`, `MenuBarView.swift`, `PresetGridView.swift`, `SettingsView.swift`, `ShortcutSettingsView.swift`; `App/AppCoordinator.swift`, `AppDelegate.swift`, `AppState.swift`, `DisplayShiftApp.swift`, `StatusItemCoordinator.swift`). No file was pending/absent. No source file was modified.

**Legend:** ✅ compliant · ⚠️ partial / gap · ❌ missing
**Severity:** BLOCKER > MAJOR > MINOR > NIT

---

## 1. Spec compliance checklist

### §9 — Menu bar interface

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 9.1 | Accessory app via `LSUIElement`, no Dock icon | ✅ | `Resources/Info.plist:23-24`; `App/AppDelegate.swift:21` (`setActivationPolicy(.accessory)`); `App/DisplayShiftApp.swift:11-14` (only a `Settings` scene, no `MenuBarExtra`) |
| 9.2 | Template icon representing two monitors, legible in light/dark | ✅ (NIT on fallback) | `App/StatusItemCoordinator.swift:58-63` — `NSImage(systemSymbolName: "rectangle.on.rectangle", accessibilityDescription: "DisplayShift")`, `image.isTemplate = true`; fallback `button.title = "⇄"` at `:65` is not a two-monitor glyph (see N-6) |
| 9.3 | Popover ~300–360 pt wide | ✅ (⚠️ no upper clamp) | `Views/MenuBarView.swift:32` (`.frame(width: 320)`); `App/StatusItemCoordinator.swift:116-121` uses `max(320, fitting.width)` with no 360 ceiling (N-1) |
| 9.4 | Header: app icon, "DisplayShift", connection status, number of active displays | ✅ | `Views/MenuBarView.swift:43-68` (icon `:46`, name `:48`, status dot + text `:50-60`, count `:63-66`) |
| 9.5 | Live preview with TRUE relative aspect ratios and logical dimensions | ✅ | `Views/DisplayPreviewView.swift:157-184`, `PreviewItem.rect` from `display.frame` at `:215`; arithmetic verified in §4 |
| 9.6 | Preview reflects CURRENT REAL system arrangement | ✅ | `App/AppState.swift:151-158` (detect from live display list); `Views/MenuBarView.swift:92` passes `appState.displays`; `App/AppCoordinator.swift:91-93` (monitor → state) |
| 9.7 | Each display named in preview | ✅ (size-gated) | `Views/DisplayPreviewView.swift:127-135` — name rendered when `rect.width > 54 && rect.height > 22`; in the 320 pt popover both sample displays clear this (§4) |
| 9.8 | Primary subtly indicated | ✅ | `Views/DisplayPreviewView.swift:137-143` (`star.fill`, hidden from VO but spoken in the per-display label at `:205`) |
| 9.9 | Displays distinguishable | ⚠️ | `Views/DisplayPreviewView.swift:118-125` (accent fill for external, neutral for built-in) plus text label `:127-135`; in compact previews labels are suppressed → color-only (F-3) |
| 9.10 | Both displays fit in preview area | ✅ | `Views/DisplayPreviewView.swift:173-182` (uniform scale + centring); sample verified in §4 |
| 9.11 | Negative global coordinates supported | ✅ | `Views/DisplayPreviewView.swift:159-160` subtracts `bounds.minX/minY`; union via `CGRect.union` `:221-226`; `DisplayInfo.frame` at `Models/DisplayInfo.swift:39` keeps signed origins |
| 9.12 | Preview updates after external changes (System Settings) | ✅ | `App/AppCoordinator.swift:91-93`; `App/AppState.swift:146-158`; manual `Views/DisplayInformationView.swift:30-35` |
| 9.13 | Never shows a simulated arrangement as real before verification | ✅ | Live preview uses `appState.displays` (`Views/MenuBarView.swift:92`); synthetic layouts only in preset constructors `Views/DisplayPreviewView.swift:51-90`, used by preset grid `Views/PresetGridView.swift:38` and settings `Views/ArrangementSettingsView.swift:89,135` with explicit preset titles; apply verified before success `Services/DisplayConfigurationService.swift:242-248` before `App/AppState.swift:293-299` |
| 9.14 | Primary controls: Horizontal, Vertical, Toggle, Swap | ✅ | `Views/ArrangementControlsView.swift:10-50` |
| 9.15 | Swap icon adapts to orientation | ✅ | `Views/ArrangementControlsView.swift:62-66` — vertical `arrow.up.arrow.down`, horizontal `arrow.left.arrow.right` |
| 9.16 | Preset selector: 2×2 grid of compact previews | ✅ | `Views/PresetGridView.swift:8-24,30-82`; previews at `:38` |
| 9.17 | Preset previews communicate external vs built-in | ⚠️ | `Views/DisplayPreviewView.swift:118-125` with `showsLabels: false` (`Views/PresetGridView.swift:38`) → color-only inside the diagram (F-3); caption `:46` and VO label `:79` carry the meaning |
| 9.18 | Active preset highlighted | ✅ | `Views/PresetGridView.swift:31,53-57,63-72` (accent fill/border + checkmark + `accessibilityValue` `:80`) |
| 9.19 | Preferred H/V presets indicated | ✅ | `Views/PresetGridView.swift:32,49-51,84-101,110-113` (star + H/V badge; value text) |
| 9.20 | Secondary: Undo, Settings, Launch at Login, About, Quit | ✅ | `Views/MenuBarView.swift:110-149` |
| 9.21 | Direct-click mode optional and NOT default | ✅ | `Models/DisplayPreferences.swift:40` (`false`); `App/StatusItemCoordinator.swift:86-101` (right/Control-click opens popover); `Views/GeneralSettingsView.swift:19-20` |

### §10 — Global shortcuts in UI

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 10.1 | Shortcuts shown beside corresponding commands | ⚠️ | 4/5 shown: `Views/ArrangementControlsView.swift:88-93` for H/V/Toggle/Swap. Undo has configurable `.undoLast` (`Models/DisplayPreferences.swift:20`) but its button `Views/MenuBarView.swift:121-128` shows no shortcut (F-2). Shortcut text is `accessibilityHidden(true)` at `Views/ArrangementControlsView.swift:92` (F-6) |
| 10.2 | Customizable | ✅ | `Views/ShortcutSettingsView.swift:110-118,241-266` (local key recorder + Apply `:157-163`); `App/AppState.swift:410-425` |
| 10.3 | Individually disableable | ✅ | `Views/ShortcutSettingsView.swift:104-108` (per-row Enabled switch); `App/AppState.swift:415-419` |
| 10.4 | Persisted | ✅ | `App/AppState.swift:357-365,422-425`; `Models/DisplayPreferences.swift:70,110-121` (JSON in `UserDefaults`) |
| 10.5 | Duplicate detection surfaced | ✅ | `Views/ShortcutSettingsView.swift:45-51,132-134,172-174,206-237`; error copy `Models/DisplayConfigurationError.swift:48`; persisted-side detection `App/AppState.swift:125-137` |

### §11 — Settings window

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 11.1 | Tabs: General / Arrangements / Keyboard Shortcuts / Displays / About | ✅ | `Views/SettingsView.swift:8-22` |
| 11.2 | General — launch at login | ✅ | `Views/GeneralSettingsView.swift:10-15` |
| 11.3 | General — arrangement-change confirmation | ✅ | `Views/GeneralSettingsView.swift:18` |
| 11.4 | General — menu bar icon behavior | ✅ | `Views/GeneralSettingsView.swift:19-20` (direct-click toggle) |
| 11.5 | General — remember last used display positions | ✅ | `Views/GeneralSettingsView.swift:24-25` |
| 11.6 | General — restore defaults | ✅ | `Views/GeneralSettingsView.swift:35-63` (with confirmation dialog) |
| 11.7 | Arrangements — preferred horizontal / vertical | ✅ | `Views/ArrangementSettingsView.swift:29-53,81-124,151-163` |
| 11.8 | Arrangements — automatic center alignment (center default) | ✅ | `Models/DisplayPreferences.swift:32-33`; `Views/ArrangementSettingsView.swift:167-175` (invalid stored values fall back to `.center`); `App/AppState.swift:306-315` |
| 11.9 | Arrangements — direct selection of all four presets | ✅ | `Views/ArrangementSettingsView.swift:30-31,43-44` (2 H + 2 V rows), `Apply` buttons `:117-123` |
| 11.10 | Arrangements — preview of preferred configs | ✅ | `Views/ArrangementSettingsView.swift:55-68,126-147` |
| 11.11 | Optional alignment modes (H: top/center/bottom; V: left/center/right) | ✅ | `Views/ArrangementSettingsView.swift:15-21,33-38,46-52`; validity `Models/DisplayGeometry.swift:24-33` |
| 11.12 | Keyboard Shortcuts — record / edit / disable / reset | ✅ | `Views/ShortcutSettingsView.swift:104-127,151-159,202-204,241-274` |
| 11.13 | Displays — name | ✅ | `Views/DisplayInformationView.swift:60-63` |
| 11.14 | Displays — built-in/external and primary/secondary | ✅ | `Views/DisplayInformationView.swift:57,65-69` (text badges, not color-only) |
| 11.15 | Displays — logical resolution, pixel resolution, refresh rate | ✅ | `Views/DisplayInformationView.swift:73-75` |
| 11.16 | Displays — global coordinates | ✅ | `Views/DisplayInformationView.swift:76` ("Position: x …, y …", signed values preserved) |
| 11.17 | Displays — scaling, rotation | ✅ | `Views/DisplayInformationView.swift:77-78` |
| 11.18 | Displays — refresh button + copy-diagnostic button | ✅ | `Views/DisplayInformationView.swift:29-47`; `App/AppState.swift:466-472` |
| 11.19 | About — name, version+build, description, privacy, licence, links only when available | ✅ | `Views/AboutView.swift:9-41`; version/build `:49-54`. No links shown, which is permitted |

### §12 — State management

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 12.1 | Distinct: verified system arrangement / preferred H,V / last-used H,V / previous snapshot / pending request / connection state / errors | ✅ | `App/AppState.swift:15-29` (`displays`, `detectedArrangement`, `preferences`, `lastSnapshot`, `pendingPreset`, `connectionState`, `lastError`, `isApplying`) |
| 12.2 | Arrangement detected from actual rectangles, not last action | ✅ | `App/AppState.swift:151-158`; `Engine/ArrangementDetector.swift:23-65` (frame matching) / `:74-94` (orientation inference) |
| 12.3 | Custom arrangements not silently overwritten at launch | ✅ | `App/AppState.swift:68-70` (init only calls `refreshDisplays`), `:145-148`; `App/AppCoordinator.swift:112-120` |
| 12.4 | Toggle from custom: infer orientation, else preferred horizontal fallback | ✅ | `App/AppState.swift:101-108`; `Models/DisplayPreferences.swift:134-151` (`orientation ?? .horizontal` → targets vertical preset) |
| 12.5 | Swap DISABLED (not crash) when orientation cannot be inferred | ✅ | `App/AppState.swift:110-113`, `Models/DisplayPreferences.swift:157-174`; UI gating `Views/ArrangementControlsView.swift:44,101`; guard message `App/AppState.swift:195-197` |
| 12.6 | Rapid hotkeys must not overlap transactions | ✅ | `App/AppState.swift:266-278` (`beginTransaction` / `endTransaction` guard); second layer `Services/DisplayConfigurationService.swift:180-196,334-346` |
| 12.7 | Undo stores pre-change snapshot for every successful change, including custom | ✅ | `App/AppState.swift:283-295` (`captureSnapshot` before apply; `lastSnapshot` published only after `try await applier.apply` succeeds) |
| 12.8 | Snapshot validated before restore | ✅ | `App/AppState.swift:324-334` (ID set + logical sizes); `Services/DisplayConfigurationService.swift:153-159` (`GeometryValidator.validateSnapshot`); origin-level validation not performed (N-4) |
| 12.9 | Preference changes persisted | ✅ | `App/AppState.swift:357-365,367-372`; `Models/DisplayPreferences.swift:110-121` |
| 12.10 | Remember-last-used updated only per spec | ✅ | `App/AppState.swift:435-444` (only when `rememberLastUsed` and only after a successful apply at `:296`); `Models/DisplayPreferences.swift:176-190` |

### §14 — Error handling in UI

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 14.1 | No crash on monitor disconnect / reconfiguration mid-operation | ✅ | `App/AppState.swift:151-158,166-167,242-262,287-303` (re-read + error returns + `do/catch`); `Services/DisplayConfigurationService.swift:213-248` (cancel + rollback) |
| 14.2 | Meaningful message — single display | ✅ | `Views/DisplayStatusView.swift:29-35`; `Models/DisplayConfigurationError.swift:26-27` |
| 14.3 | Meaningful message — no external | ✅ | `Views/DisplayStatusView.swift:29-35`; `Models/DisplayConfigurationError.swift:30-31` |
| 14.4 | Meaningful message — clamshell | ✅ | `Views/DisplayStatusView.swift:36-42`; `Models/DisplayConfigurationError.swift:28-29,36-37` |
| 14.5 | Meaningful message — mirrored | ✅ | `Views/DisplayStatusView.swift:43-49`; `Models/DisplayConfigurationError.swift:32-33` |
| 14.6 | Meaningful message — >2 displays | ✅ | `Views/DisplayStatusView.swift:50-56`; `Models/DisplayConfigurationError.swift:34-35` |
| 14.7 | Meaningful messages — begin/apply/complete failures | ✅ | `Services/DisplayConfigurationService.swift:213-239`; surfaced via `App/AppState.swift:300-302,495-501` and rendered `Views/ArrangementControlsView.swift:52-56` / `Views/DisplayStatusView.swift:119-135` |
| 14.8 | Meaningful message — unexpected arrangement after apply | ✅ | `Services/DisplayConfigurationService.swift:242-248` (`verificationFailed` + rollback); copy `Models/DisplayConfigurationError.swift:44-45` |
| 14.9 | Meaningful message — hotkey conflict / registration failure | ✅ | `Models/DisplayConfigurationError.swift:48-51`; `App/AppCoordinator.swift:152-159`; `Views/ShortcutSettingsView.swift:45-51,219-237` |
| 14.10 | Meaningful message — login-registration failure | ✅ | `App/AppState.swift:448-462`; `Models/DisplayConfigurationError.swift:52-53` |
| 14.11 | Arrangement controls disabled when unsupported | ✅ | `Views/ArrangementControlsView.swift:68-70,101`; `App/AppState.swift:92-94,110-113` |
| 14.12 | Settings + Quit stay accessible | ✅ | `Views/MenuBarView.swift:130-149` (no `.disabled` on Settings/About/Quit) |
| 14.13 | Generic `.error` state has an accurate user message | ⚠️ | `App/AppState.swift:350-351` maps `.error` to `.noExternalMonitor` → "No external monitor was found", but `.error` also means "no active displays" (`Services/DisplayDiscoveryService.swift:189,208`) (F-4) |

### §15 — Design

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 15.1 | Native SwiftUI typography / SF Symbols / system colors | ✅ | e.g. `Views/MenuBarView.swift:48-66`, `Views/DisplayStatusView.swift:91-102`, `Views/DisplayInformationView.swift:57-80` |
| 15.2 | Automatic light/dark | ✅ | `Color(nsColor: .windowBackgroundColor/.controlBackgroundColor/.separatorColor)` at `Views/MenuBarView.swift:96,100`, `Views/DisplayPreviewView.swift:119-125`, `Views/DisplayStatusView.swift:110` |
| 15.3 | Native controls | ✅ | `Toggle`, `Button`, `Picker`, `Form`, `TabView`, `.buttonStyle(.bordered/.plain)`, `.toggleStyle(.switch)` throughout |
| 15.4 | Restrained accent use | ✅ | Accent used for active preset border/fill `Views/PresetGridView.swift:63-72`, external display `Views/DisplayPreviewView.swift:120,124`, selection `Views/ArrangementSettingsView.swift:108` |
| 15.5 | Consistent spacing | ✅ | Uniform 6/8/12/14 pt scales, e.g. `Views/MenuBarView.swift:14,31,45,109`; `Views/PresetGridView.swift:8-11,37-39` |
| 15.6 | Subtle transitions, no excessive animation | ✅ (⚠️ popover) | `Views/MenuBarView.swift:33` and `Views/DisplayPreviewView.swift:106` use 0.15 s easeInOut gated by Reduce Motion; `App/StatusItemCoordinator.swift:30` `popover.animates = true` is NOT gated (F-1) |
| 15.7 | No gradients, no custom window chrome | ✅ | No `Gradient`/`LinearGradient` or custom title-bar code in any view; standard `Settings` scene `App/DisplayShiftApp.swift:11-14` |
| 15.8 | Blue/system accent for external, neutral for built-in | ✅ | `Views/DisplayPreviewView.swift:118-125` |
| 15.9 | NOT color-only identification | ⚠️ | Compact diagrams suppress names and primary star (`Views/DisplayPreviewView.swift:127,137`), leaving color as the only in-diagram cue for built-in vs external (F-3) |
| 15.10 | Designed for rapid operation | ✅ | Direct-click option `App/StatusItemCoordinator.swift:91-98`; four one-tap controls `Views/ArrangementControlsView.swift:10-50`; transient popover `App/StatusItemCoordinator.swift:29` |

### §16 — Accessibility

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 16.1 | VoiceOver + keyboard navigation usable | ✅ | Native SwiftUI/AppKit controls; full label inventory in §3 |
| 16.2 | Meaningful labels for EVERY button | ⚠️ | All buttons have labels; one label is wrong while recording (F-5); one tooltip/label mismatch candidate in preview container (N-5) |
| 16.3 | Explicit labels for all four presets, including the exact vertical example | ✅ | `Models/DisplayArrangement.swift:37-47`; exact target string at `:44`; consumed at `Views/PresetGridView.swift:79`, `Views/DisplayPreviewView.swift:89,108`, `Views/ArrangementSettingsView.swift:141` — verified in §3 |
| 16.4 | Accessible description of current arrangement | ✅ | `Views/DisplayPreviewView.swift:228-265` (summary + per-display relationship), `:107-108` (container label), `:146-147` (per-display labels) |
| 16.5 | Proper focus order | ✅ | Native SwiftUI layout-order traversal in `Views/MenuBarView.swift:14-30`, `Views/SettingsView.swift:8-23` |
| 16.6 | Keyboard navigation | ✅ | Buttons/toggles/pickers + `.keyboardShortcut(.defaultAction)` `Views/ShortcutSettingsView.swift:160`; no tap-gesture-only controls found |
| 16.7 | Increase Contrast support | ⚠️ | No `@Environment(\.accessibilityContrast)` usage anywhere (verified by full-repo grep); adaptive `nsColor` system colors are used, but low-opacity accent fill `Views/DisplayPreviewView.swift:120` has no contrast-specific handling (N-3) |
| 16.8 | Reduce Motion support | ⚠️ | Content animations gated `Views/MenuBarView.swift:10,33`, `Views/DisplayPreviewView.swift:41,106`; status-item popover animation not gated `App/StatusItemCoordinator.swift:30` (F-1) |
| 16.9 | NOTHING communicated solely by color | ⚠️ | Status dot/error icons are redundant with text (`Views/MenuBarView.swift:54-60`, `Views/DisplayStatusView.swift:94,113,127,134,147,154`), active/presets redundant with checkmark/value (`Views/PresetGridView.swift:54-56,80`); compact diagram exception F-3 |
| 16.10 | Accessible error/status messages | ✅ | `Views/DisplayStatusView.swift:112-113,133-134,153-154`; `Views/ArrangementControlsView.swift:52-56` |
| 16.11 | Tooltips for icon-only controls | ✅ | All icon-only buttons have `.help`: Undo/Settings/About/Quit `Views/MenuBarView.swift:127,133,141,147`; shortcut reset `Views/ShortcutSettingsView.swift:126`; menu bar item has `accessibilityDescription` `App/StatusItemCoordinator.swift:58-61` |
| 16.12 | Usable without visually inspecting the arrangement diagram | ✅ | Full preset descriptions `Models/DisplayArrangement.swift:37-47`, live summary `Views/DisplayPreviewView.swift:228-237`, per-display geometry spoken `:204-216`, text values in Displays tab `Views/DisplayInformationView.swift:72-80` |

**Summary counts:** ✅ 81 · ⚠️ 9 · ❌ 0 (of 90 audited requirement rows). Rows marked "✅ (…)" carry a NIT or note but are counted as compliant.

---

## 2. Findings table

| ID | Severity | File:line | Issue | Spec ref | One-line fix |
|---|---|---|---|---|---|
| F-1 | **MINOR** | `App/StatusItemCoordinator.swift:30` | `popover.animates = true` is unconditional while all SwiftUI animations are Reduce-Motion-gated (`Views/MenuBarView.swift:33`, `Views/DisplayPreviewView.swift:106`) | §15.6, §16.8 | Set `popover.animates = !NSWorkspace.shared.accessibilityShouldUseReduceMotion` (or `!AXIsReduceMotionEnabled()`) in `init`. |
| F-2 | **MINOR** | `Views/MenuBarView.swift:121-128`; `Views/ArrangementControlsView.swift:88-93` | Undo is a configurable shortcut action (`Models/DisplayPreferences.swift:20`) but its popover button shows no key labels, unlike the other four commands | §10.1 | Reuse the shortcut-label rendering in the Undo button (e.g. `Label`/`.help` with `shortcutLabel(for: .undoLast)`). |
| F-3 | **MINOR** | `Views/DisplayPreviewView.swift:118-125,127,137`; `Views/PresetGridView.swift:38`; `Views/ArrangementSettingsView.swift:89,135` | In compact preset diagrams (`showsLabels: false`) the name text and primary star are suppressed by the size gates, so built-in vs external is conveyed by fill/stroke color alone | §9.9, §9.17, §15.9, §16.9 | Give built-in and external different non-color shapes/symbols (e.g. laptop vs rectangle glyph or solid vs dashed stroke) that are not gated by rect size. |
| F-4 | **MINOR** | `App/AppState.swift:350-351` | `.error` connection state is mapped to `.noExternalMonitor`, producing "No external monitor was found" even when the real cause is "no active displays / unreadable configuration" (`Services/DisplayDiscoveryService.swift:189,208`) | §14 | Map `.error` to a dedicated read-failure message (e.g. `.invalidLayout("Display configuration could not be read")`). |
| F-5 | **MINOR** | `Views/ShortcutSettingsView.swift:110-118` | Button text changes to "Cancel" while recording, but `.accessibilityLabel` always says "Record a new shortcut for …" — VoiceOver announces the wrong action | §16.2 | Make the label conditional: "Cancel shortcut recording for …" when `recordingAction == action`. |
| F-6 | **MINOR** | `Views/ArrangementControlsView.swift:88-93` | Visible shortcut text is `.accessibilityHidden(true)` and is not included in `.accessibilityLabel`/`.accessibilityHint` (`:103-104`), so VoiceOver users cannot hear the assigned shortcut | §10.1, §16.1 | Append the shortcut description to the button's `accessibilityLabel` or `accessibilityHint` instead of hiding it from the accessibility tree. |
| N-1 | NIT | `App/StatusItemCoordinator.swift:116-121` | Popover width is `max(320, fitting.width)` with no upper bound; ideal width is fixed at 320 (`Views/MenuBarView.swift:32`), but localization could push it past the 360 pt target | §9.3 | Clamp: `min(360, max(320, fitting.width))`. |
| N-2 | NIT | `App/AppState.swift:324-334` | Undo snapshot validation checks display IDs and logical sizes but not origins, so a stale-position snapshot still passes | §12.8 | Include stored origins (with the existing 1 pt tolerance) in `snapshotMatchesCurrentDisplays`. |
| N-3 | NIT | no `@Environment(\.accessibilityContrast)` anywhere; `Views/DisplayPreviewView.swift:120` | No explicit Increase Contrast adaptation; external fill uses `accentColor.opacity(0.22)`, which may become indistinct under high contrast | §16.7 | Avoid low-opacity fills under high contrast (use a solid contrasting fill plus the existing 0.9-opacity border). |
| N-4 | NIT | `Views/MenuBarView.swift:102` | Outer `.accessibilityLabel("Current arrangement")` wraps a child that already exposes the detailed summary (`Views/DisplayPreviewView.swift:108`); may mask the detailed description in VoiceOver — needs on-device verification | §16.4 | Move `DisplayPreviewView`'s summary onto this container with `.accessibilityElement(children: .contain)` and remove the duplicate outer label. |
| N-5 | NIT | `App/AppState.swift:507-516` | `confirmationMessage` is not cleared by `beginTransaction()` (`:268-273`), so a previous "External display moved…" can linger while a new apply starts | §15.5 | Set `confirmationMessage = nil` in `beginTransaction()` and cancel `confirmationTask`. |
| N-6 | NIT | `App/StatusItemCoordinator.swift:65` | SF-Symbol failure fallback is `button.title = "⇄"` — neither a two-monitor icon nor a template image | §9.2 | Fall back to a bundled template PNG of two monitors instead of a Unicode glyph. |
| N-7 | NIT | `App/AppState.swift:87-90`; `Views/MenuBarView.swift:63` | Header count is `displays.count`; `DisplayDiscoveryService.swift:50-77` can fall back to the *online* list, which may include inactive displays | §9.4 | Count `displays.filter(\.isActive).count` for the header. |

**No BLOCKER or MAJOR findings.** The app's architecture, state machine, and core UI spec coverage are strong; the gaps above are localized accessibility/UX refinements.

---

## 3. Accessibility deep-check

### 3.1 Every button / control found, with label + tooltip

| Control | File:line | Visible label | `.help` tooltip | `.accessibilityLabel` | Verdict |
|---|---|---|---|---|---|
| Menu bar status item button | `App/StatusItemCoordinator.swift:58-71` | template two-monitor image / "⇄" fallback | — | `NSImage(..., accessibilityDescription: "DisplayShift")` `:60` | ✅ |
| Launch at Login toggle (popover) | `Views/MenuBarView.swift:110-117` | "Launch at Login" | "Open DisplayShift automatically when you log in" `:116` | "Launch at Login" `:117` | ✅ |
| Undo button | `Views/MenuBarView.swift:121-128` | icon only (`arrow.uturn.backward`) | `undoHelp` `:127,162-166` | "Undo last arrangement change" `:128` | ✅ (shortcut not shown — F-2) |
| Settings button | `Views/MenuBarView.swift:130-134` | icon only (`gearshape`) | "Open DisplayShift settings" `:133` | "Settings" `:134` | ✅ |
| About button | `Views/MenuBarView.swift:136-142` | icon only (`info.circle`) | "About DisplayShift" `:141` | "About DisplayShift" `:142` | ✅ |
| Quit button | `Views/MenuBarView.swift:144-148` | icon only (`power`) | "Quit DisplayShift" `:147` | "Quit DisplayShift" `:148` | ✅ |
| Horizontal control | `Views/ArrangementControlsView.swift:10-18` | "Horizontal" + icon + key | "Horizontal (⌃⌥H)" `:102` | "Apply horizontal arrangement" `:14,103`; hint `:15,104` | ✅ |
| Vertical control | `Views/ArrangementControlsView.swift:19-27` | "Vertical" + icon + key | "Vertical (⌃⌥V)" | "Apply vertical arrangement" `:23,103` | ✅ |
| Toggle control | `Views/ArrangementControlsView.swift:31-39` | "Toggle" + icon + key | "Toggle (⌃⌥D)" | "Toggle arrangement" `:35,103` | ✅ |
| Swap control | `Views/ArrangementControlsView.swift:40-49` | "Swap" + adaptive icon + key | "Swap (⌃⌥S)" | "Swap displays" `:45,103`; disabled when unsafe `:44,101` | ✅ |
| Preset cells ×4 | `Views/PresetGridView.swift:34-82` | compact preview + "Ext. Left/Right/Above/Below" `:46` | `preset.accessibilityDescription` `:78` | `preset.accessibilityDescription` `:79`; value `:80`; hint `:81` | ✅ |
| General — Launch at login | `Views/GeneralSettingsView.swift:10-15` | "Launch at login" | — (labeled text switch) | "Launch DisplayShift at login" `:11` | ✅ |
| General — Show confirmation | `Views/GeneralSettingsView.swift:18` | "Show arrangement-change confirmation" | — | implicit from label | ✅ |
| General — Direct click | `Views/GeneralSettingsView.swift:19-20` | "Menu bar icon click toggles arrangement" + explanation | — | implicit from label | ✅ |
| General — Remember last used | `Views/GeneralSettingsView.swift:24-25` | "Remember last used display positions" + explanation | — | implicit from label | ✅ |
| General — Session only | `Views/GeneralSettingsView.swift:29-30` | "Keep changes for this session only" + explanation | — | implicit from label | ✅ |
| General — Restore Defaults… | `Views/GeneralSettingsView.swift:36-39` | "Restore Defaults…" | — | "Restore all settings to their defaults" `:39` | ✅ |
| Dialog — Restore Defaults / Cancel | `Views/GeneralSettingsView.swift:57-60` | "Restore Defaults" / "Cancel" | — | system labels | ✅ |
| Arrangements — preset select ×4 | `Views/ArrangementSettingsView.swift:85-115` | full title + "Side by side"/"Stacked" + checkmark | — | "Use … as the preferred … arrangement" `:114`; `.isSelected` `:115` | ✅ |
| Arrangements — Apply ×4 | `Views/ArrangementSettingsView.swift:117-123` | "Apply" | — | "Apply … now" `:122` | ✅ |
| Arrangements — H alignment picker | `Views/ArrangementSettingsView.swift:33-38` | "Alignment" segmented | — | "Horizontal alignment" `:39` | ✅ |
| Arrangements — V alignment picker | `Views/ArrangementSettingsView.swift:46-52` | "Alignment" segmented | — | "Vertical alignment" `:52` | ✅ |
| Shortcuts — Enabled switch ×5 | `Views/ShortcutSettingsView.swift:104-108` | visually hidden label | — | "Enable shortcut for …" `:108` | ✅ |
| Shortcuts — Record/Cancel ×5 | `Views/ShortcutSettingsView.swift:110-118` | "Record" / "Cancel" | — | always "Record a new shortcut for …" `:118` | ⚠️ **F-5** |
| Shortcuts — Reset ×5 | `Views/ShortcutSettingsView.swift:120-127` | icon only (`arrow.counterclockwise`) | "Reset … to its default shortcut" `:126` | same `:127` | ✅ |
| Shortcuts — Restore Defaults | `Views/ShortcutSettingsView.swift:151-155` | "Restore Defaults" | — | "Restore default shortcuts" `:155` | ✅ |
| Shortcuts — Apply | `Views/ShortcutSettingsView.swift:157-163` | "Apply" | — | "Apply shortcut changes" `:162`; hint `:163` | ✅ |
| Displays — Refresh | `Views/DisplayInformationView.swift:30-35` | "Refresh" + icon | — | "Refresh display information" `:35` | ✅ |
| Displays — Copy Diagnostic Report | `Views/DisplayInformationView.swift:39-46` | "Copy Diagnostic Report"/"Copied" | — | "Copy diagnostic report to the clipboard" `:46` | ✅ |
| Displays — info rows / badges | `Views/DisplayInformationView.swift:65-80,93-114` | text | — | card summary `:90,120-133`; children retained via `.contain` `:89` | ✅ |
| Preview shapes (interactive content, not buttons) | `Views/DisplayPreviewView.swift:113-148` | name text `:128`, star `:138` hidden | — | "Built-in/External display {name}, primary, W by H points, {relationship}" `:204-216,147` | ✅ |

### 3.2 Icon-only controls lacking a tooltip

**None.** Every icon-only `Button` carries `.help`: `Views/MenuBarView.swift:127,133,141,147` and `Views/ShortcutSettingsView.swift:126`. Decorative images are explicitly hidden: status dot `Views/MenuBarView.swift:54`, app icon `:187`, status symbol `Views/DisplayStatusView.swift:94`, error/confirmation symbols `:127,147`, preset checkmark `Views/PresetGridView.swift:56`, preferred badge `:92`, primary star `Views/DisplayPreviewView.swift:142`, arrangement-row checkmark `Views/ArrangementSettingsView.swift:109`, display icon `Views/DisplayInformationView.swift:59` — all redundant with text.

### 3.3 Color-only state

| State | Non-color cue | Verdict |
|---|---|---|
| Connection status | Text "Ready" / "No external monitor" / etc. + distinct SF Symbols (`Views/DisplayStatusView.swift:20-71,90-113`); dot hidden from VO `Views/MenuBarView.swift:54` | ✅ |
| Error / confirmation | Text + `exclamationmark.triangle.fill` / `checkmark.circle.fill` + "Error." / "Confirmed." prefixes (`Views/DisplayStatusView.swift:118-155`) | ✅ |
| Active preset | Checkmark image + `accessibilityValue("Current arrangement")` (`Views/PresetGridView.swift:53-57,80`) | ✅ |
| Preferred preset | "H"/"V" text badge + `accessibilityValue("Preferred … arrangement")` (`Views/PresetGridView.swift:84-92,110-113`) | ✅ |
| Primary display | `star.fill` icon + ", primary" in spoken label (`Views/DisplayPreviewView.swift:137-143,205`) | ✅ |
| Built-in / external in card | Text badges "Built-in"/"External", "Primary"/"Secondary" (`Views/DisplayInformationView.swift:65-66`) | ✅ |
| Built-in / external inside compact preview diagrams | Only fill/stroke color; name label gated by size (`Views/DisplayPreviewView.swift:127`) and `showsLabels: false` at `Views/PresetGridView.swift:38` / `Views/ArrangementSettingsView.swift:89,135` | ⚠️ **F-3** |

### 3.4 Reduce Motion gating

| Animation | Gated? | Evidence |
|---|---|---|
| Popover content layout transitions (0.15 s easeInOut) | ✅ | `Views/MenuBarView.swift:10,33` |
| Preview rect transitions (0.15 s easeInOut) | ✅ | `Views/DisplayPreviewView.swift:41,106` |
| Popover open/close animation | ❌ | `App/StatusItemCoordinator.swift:29-30` — `popover.animates = true`, no Reduce Motion read → **F-1** |
| "Copied" feedback | ✅ (no animation, text swap only) | `Views/DisplayInformationView.swift:135-141` |

### 3.5 Exact example-label verification

Requirement (§16): the default vertical arrangement must be describable as
`"Vertical arrangement. External monitor above. Built-in MacBook display below. Horizontally centred."`

- **Source:** `Models/DisplayArrangement.swift:43-44` returns exactly that string for `ArrangementPreset.verticalExternalAbove` (including British "centred").
- **Reaches VoiceOver via:** `Views/PresetGridView.swift:79` (`.accessibilityLabel(Text(preset.accessibilityDescription))`) and `:78` (same string as `.help`); `Views/DisplayPreviewView.swift:89` → `:108` for preset previews; `Views/ArrangementSettingsView.swift:141` as visible text.
- **Also reachable via settings row:** `Views/ArrangementSettingsView.swift:114` produces a longer but equally explicit phrasing ("Use External Above as the preferred vertical arrangement").
- **Verdict: ✅ achievable exactly as written.** No truncation, interpolation, or localization layer alters it.
- Caveat (N-4): in the popover, the outer `.accessibilityLabel("Current arrangement")` at `Views/MenuBarView.swift:102` sits above the child preview's detailed label; the exact preset description itself is on the preset-grid buttons and is unaffected by that wrapper.

---

## 4. Preview correctness — `Views/DisplayPreviewView.swift`

### 4.1 Scaling pipeline trace

1. **Data source (real view):** `init(displays:)` `:44-49` builds `PreviewItem`s from `DisplayInfo.frame` (`:215`), where `frame = CGRect(origin: origin, size: logicalSize)` (`Models/DisplayInfo.swift:39`). No synthetic geometry enters the live view.
2. **Coordinate space:** doc comment `:32-34` states Quartz global points with y increasing downward, matching SwiftUI — no flip needed. ✅
3. **Bounding rect:** `PreviewItem.boundingRect(of:)` `:221-226` reduces with `CGRect.union`, so negative minima are preserved rather than clamped. ✅
4. **Uniform scale:** `geometry(in:)` `:167-184` computes `scale = min(availableWidth/bounds.width, availableHeight/bounds.height)` at `:176` and uses the single `scale` for both axes in `rect(for:)` `:157-164`. **Relative aspect ratios are preserved** (the only exception is the visibility floor `max(2, …)` at `:161-162`, which only affects degenerate sub-pixel rects).
5. **Negative coordinates:** `rect(for:)` translates by `(item.rect.minX - bounds.minX, item.rect.minY - bounds.minY)` at `:159-160`, so a display at `x = −2560` maps into the container correctly. ✅
6. **Centring/fit:** `offset` `(size.width − scaledWidth)/2, (size.height − scaledHeight)/2` at `:179-182`; with `inset = 8` `:173-175`, both displays fit by construction. ✅
7. **Placement:** `.frame(width:rect.width, height:rect.height).position(x:rect.midX, y:rect.midY)` `:97-100` places each shape exactly at the computed rect. ✅

### 4.2 Worked arithmetic — external 2560×1440 at (−2560, −242), built-in 1470×956 at (0, 0)

**Input frames**
- External E: `(minX: −2560, minY: −242, w: 2560, h: 1440)` → maxX 0, maxY 1198
- Built-in B: `(minX: 0, minY: 0, w: 1470, h: 956)` → maxX 1470, maxY 956

**Union bounds** (`:221-226`)
- `minX = −2560`, `minY = −242`
- `width = 1470 − (−2560) = 4030`, `height = 1198 − (−242) = 1440`

**Container size** — popover root width 320 (`Views/MenuBarView.swift:32`), outer padding 14 (`_:31`) → 292; preview `.padding(6)` (`_:93`) → `proxy.size ≈ 280 × 96` (height from `:92`).

**Scale** (`:173-183`)
- `availableWidth = 280 − 16 = 264`; `availableHeight = 96 − 16 = 80`
- `scaleX = 264 / 4030 ≈ 0.06551`; `scaleY = 80 / 1440 ≈ 0.05556`
- `scale = 0.05556` (height-limited)
- `scaledWidth = 4030 × 0.05556 ≈ 223.89`; `scaledHeight = 80`
- `offset = ((280 − 223.89)/2, (96 − 80)/2) ≈ (28.06, 8.00)`

**External rect** (`:157-164`)
- `x = 28.06 + (−2560 − (−2560)) × 0.05556 = 28.06`
- `y = 8.00 + (−242 − (−242)) × 0.05556 = 8.00`
- `w = 2560 × 0.05556 ≈ 142.22`; `h = 1440 × 0.05556 = 80.00`
- Aspect ratio `142.22/80.00 = 1.7778 = 2560/1440` ✅

**Built-in rect**
- `x = 28.06 + (0 − (−2560)) × 0.05556 = 28.06 + 142.22 = 170.28`
- `y = 8.00 + (0 − (−242)) × 0.05556 = 8.00 + 13.44 = 21.44`
- `w = 1470 × 0.05556 ≈ 81.67`; `h = 956 × 0.05556 ≈ 53.11`
- Aspect ratio `81.67/53.11 ≈ 1.5377 = 1470/956` ✅

**Fit & topology**
- External spans x `[28.06, 170.28]`, y `[8, 88]`; built-in spans x `[170.28, 252.0]`, y `[21.44, 74.55]`.
- Both inside `280 × 96` with the 8 pt inset; `E.maxX == B.minX` (adjacent side-by-side); B vertically centred inside E's taller span — exactly the intended geometry. ✅
- Label thresholds `:127`: external `142.22×80` and built-in `81.67×53.11` both exceed `54×22`, so both names are drawn; primary star threshold `:137` (`height > 16`) is also met. ✅

**Conclusion:** preview math is correct — uniform scale, correct union/bounding arithmetic for negative coordinates, correct centring, true logical aspect ratios, and readable labels for this representative layout. The only caveat is the `max(2, …)` visibility floor `:161-162` for extremely small rects, which can marginally distort aspect ratio in degenerate cases.

---

## 5. What's solid

- **State machine discipline:** all five mutating commands share a single `beginTransaction`/`endTransaction` guard (`App/AppState.swift:266-278`), snapshots are captured before apply and only published after verified success (`:283-299`), and undo validates before restoring (`:324-334`). Launch never writes hardware state (`_:68-70`).
- **Detection from hardware, not action history:** `App/AppState.swift:151-158` + `Engine/ArrangementDetector.swift:23-65` re-derive arrangement from frames; custom layouts are preserved and Toggle/Swap degrade safely via orientation inference (`Models/DisplayPreferences.swift:134-174`).
- **Verification-based error handling:** `Services/DisplayConfigurationService.swift:198-248` covers begin/configure/complete failures, rolls back on verification failure, and `App/AppState.swift:495-501` surfaces all of it as text; Settings and Quit stay live in every state.
- **Accessibility substance:** every button has a label, every icon-only button has a tooltip, statuses/errors are text-first, all four presets expose the exact specified `accessibilityDescription`, and both live and compact previews carry spoken geometry (`Views/DisplayPreviewView.swift:197-265`).
- **Native, restrained design:** system colors and SF Symbols throughout, 0.15 s animations, no gradients or custom chrome, blue-for-external/neutral-for-built-in, and a real template menu-bar image.
- **Preview math** (§4) is genuinely correct, including negative global coordinates.
- **Settings completeness:** all five required tabs and every listed field/control are present and bound to persisted preferences.

**Bottom line:** no blockers; six MINOR and seven NIT items, concentrated in accessibility polish (Reduce Motion for the popover, shortcut discoverability/labels, non-color cues in compact diagrams) and two small message/validation refinements.
